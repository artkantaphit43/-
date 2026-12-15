# frozen_string_literal: true

require 'cgi'

module ArtK
  module PlantPipe
    # Simple HTML report windows (BOM, hydraulic check, clash list).
    module Reports
      module_function

      def esc(v)
        CGI.escapeHTML(v.to_s)
      end

      def table(headers, rows, row_class: nil)
        th = headers.map { |h| "<th>#{esc(h)}</th>" }.join
        body = rows.each_with_index.map do |r, i|
          cls = row_class ? row_class.call(i) : nil
          "<tr#{cls ? " class=\"#{cls}\"" : ''}>" + r.map { |c| "<td>#{esc(c)}</td>" }.join + '</tr>'
        end.join
        "<table><thead><tr>#{th}</tr></thead><tbody>#{body}</tbody></table>"
      end

      # Tabbed body: [[title, html], ...] – the first tab open.
      def tabs(list)
        heads = list.each_with_index.map do |(t, _), i|
          "<button class=\"tab#{i.zero? ? ' on' : ''}\" onclick=\"tab(#{i})\">#{esc(t)}</button>"
        end.join
        panes = list.each_with_index.map do |(_, html), i|
          "<section class=\"pane\"#{i.zero? ? '' : ' hidden'}>#{html}</section>"
        end.join
        "<nav class=\"tabs\">#{heads}</nav>#{panes}" \
          '<script>function tab(n){document.querySelectorAll(".tab").forEach((b,i)=>b.classList.toggle("on",i==n));' \
          'document.querySelectorAll(".pane").forEach((p,i)=>p.hidden=i!=n);}</script>'
      end

      def metres(mm, digits = 3)
        format("%.#{digits}f ม.", mm / 1000.0)
      end

      def card(label, value)
        "<div class=\"card\"><div class=\"mut\">#{esc(label)}</div><b>#{esc(value)}</b></div>"
      end

      # ตารางตัดท่อ: one bar per stock length – the pieces cut from it, the
      # saw cuts, and what is left (kept when ≥ 0.3 m, else scrap).
      def cut_plan_html(groups, kerf: CutPlan::KERF_MM)
        return '<p class="mut">ไม่มีท่อที่เป็นโมเดลท่อ (no pipe pieces)</p>' if groups.empty?

        total = groups.sum(&:count)
        len = groups.sum(&:length_mm)
        bought = groups.sum { |g| g.count * g.stock }
        out = +"<div class=\"cards\">#{card('ท่อที่ต้องซื้อ', "#{total} ท่อน")}" \
               "#{card('ความยาวที่ใช้จริง', metres(len, 2))}" \
               "#{card('ใช้ได้', bought.positive? ? "#{(len / bought * 100).round}%" : '-')}" \
               "#{card('เศษเหลือใช้ต่อได้', metres(groups.sum(&:reusable), 2))}</div>"
        groups.each do |g|
          out << "<h2>#{esc(g.material)} #{esc(g.size)} #{esc(g.rating)} — #{g.count} ท่อน " \
                 "<span class=\"mut\">(ท่อนละ #{metres(g.stock, 2)} · #{g.pieces} ชิ้น · ใช้ได้ #{g.efficiency.round}%" \
                 "#{g.joins.positive? ? " · ท่อยาวเกินท่อน ต่อเพิ่ม #{g.joins} จุด" : ''})</span></h2>"
          g.sticks.each_with_index do |s, i|
            segs = s.cuts.map do |c|
              "<span class=\"cut\" style=\"flex:#{c.round(1)}\" title=\"#{metres(c)}\">#{metres(c)}</span>"
            end.join
            if s.rest.positive?
              cls = s.reusable? ? 'rest ok' : 'rest'
              segs << "<span class=\"#{cls}\" style=\"flex:#{s.rest.round(1)}\" title=\"เศษ #{metres(s.rest)}\"></span>"
            end
            what = if s.whole && s.cuts.size == 1 then 'ใช้ทั้งท่อน (ไม่ตัด)'
                   elsif s.rest.zero? then 'ไม่เหลือเศษ'
                   else "เศษ #{metres(s.rest)} #{s.reusable? ? '(ใช้ได้)' : '(ทิ้ง)'}"
                   end
            out << "<div class=\"stick\"><div class=\"sno\">#{i + 1}</div><div class=\"bar\">#{segs}</div></div>" \
                   "<div class=\"chips mut\">#{s.cuts.map { |c| metres(c) }.join(' · ')} — #{what}</div>"
          end
        end
        out << "<p class=\"mut\">เผื่อรอยเลื่อย #{kerf.round(1)} มม./ครั้ง · ตัดท่อนยาวก่อน ลงท่อนที่เหลือเศษน้อยสุด · " \
               'ความยาวตัด = ระยะท่อ + ส่วนที่สอดเข้าข้อต่อ (socket / เกลียว) · เศษ ≥ 0.30 ม. นับว่าใช้ได้</p>'
        out
      end

      # ใบสรุปสั่งซื้อ: pipe in stock lengths (from the cutting plan), every
      # other item as counted in the BOM.
      def purchase_html(rows, groups)
        pipe = groups.map do |g|
          ["#{g.material} #{g.rating}".strip, g.size, g.count, "ท่อน (#{metres(g.stock, 1)})",
           "ใช้จริง #{metres(g.length_mm, 2)} · ใช้ได้ #{g.efficiency.round}%"]
        end
        other = rows.reject { |r| r.category == 'pipe' }.map do |r|
          ["#{Bom::CATEGORY_TH[r.category] || r.category}: #{r.description}", r.size, r.qty, unit_th(r.unit),
           [r.material, r.rating].reject { |v| v.to_s.empty? }.join(' · ')]
        end
        head = %w[รายการ ขนาด จำนวน หน่วย หมายเหตุ]
        "<div class=\"cards\">#{card('ท่อที่ต้องซื้อ', "#{groups.sum(&:count)} ท่อน")}" \
          "#{card('ข้อต่อ / อุปกรณ์', "#{other.sum { |r| r[2].is_a?(Numeric) && r[3] != 'ม.' ? r[2] : 0 }.round} ชิ้น")}</div>" \
          "<h2>ท่อ (นับจากตารางตัดท่อ)</h2>#{table(head, pipe)}" \
          "<h2>ข้อต่อ วาล์ว และอื่น ๆ</h2>#{other.empty? ? '<p class="mut">-</p>' : table(head, other)}"
      end

      def unit_th(unit)
        { 'pcs' => 'ตัว', 'm' => 'ม.', 'set' => 'ชุด', 'kg' => 'กก.' }.fetch(unit.to_s, unit.to_s)
      end

      # Show an HTML report. If +csv+ is given an "Export CSV" button saves it.
      def show(title, body_html, csv: nil, csv_name: 'report.csv', width: 1000, height: 640)
        dlg = UI::HtmlDialog.new(dialog_title: title, preferences_key: "ArtK_PlantPipe_#{title.gsub(/\W/, '')}",
                                 width: width, height: height, resizable: true,
                                 style: UI::HtmlDialog::STYLE_DIALOG)
        button = csv ? '<button onclick="sketchup.export_csv()">Export CSV (Excel)</button>' : ''
        dlg.set_html(<<~HTML)
          <!doctype html><html><head><meta charset="utf-8"><title>#{esc(title)}</title>
          <style>
            :root { --bg:#fff; --fg:#1d2330; --mut:#667085; --line:#e4e7ec; --head:#f2f4f7; --bad:#fdecea; --ok:#ecfdf3; --acc:#1570ef; }
            @media (prefers-color-scheme: dark) { :root { --bg:#1e2128; --fg:#e6e8ec; --mut:#98a2b3; --line:#343a46; --head:#262a33; --bad:#4a2323; --ok:#1f3a2b; --acc:#53b1fd; } }
            body { font: 13px/1.45 "Segoe UI", "Leelawadee UI", Tahoma, sans-serif; margin: 16px; background: var(--bg); color: var(--fg); }
            h1 { font-size: 17px; margin: 0 0 4px; } .mut { color: var(--mut); }
            table { border-collapse: collapse; width: 100%; margin: 12px 0; }
            th, td { border-bottom: 1px solid var(--line); padding: 5px 8px; text-align: left; vertical-align: top; }
            th { background: var(--head); position: sticky; top: 0; font-weight: 600; }
            tr.bad td { background: var(--bad); } tr.ok td { background: var(--ok); }
            button { background: var(--acc); color: #fff; border: 0; border-radius: 6px; padding: 7px 14px; cursor: pointer; font: inherit; }
            ul { margin: 4px 0 4px 18px; padding: 0; }
            h2 { font-size: 14px; margin: 18px 0 6px; }
            .tabs { display: flex; gap: 4px; border-bottom: 1px solid var(--line); margin: 12px 0 4px; flex-wrap: wrap; }
            .tab { background: none; color: var(--mut); border: 0; border-bottom: 2px solid transparent; border-radius: 0; padding: 7px 12px; }
            .tab.on { color: var(--fg); border-bottom-color: var(--acc); font-weight: 600; }
            .cards { display: flex; gap: 8px; flex-wrap: wrap; margin: 10px 0; }
            .card { border: 1px solid var(--line); border-radius: 8px; padding: 8px 14px; min-width: 120px; }
            .card b { font-size: 16px; }
            .stick { display: flex; align-items: center; gap: 6px; margin-top: 6px; }
            .sno { width: 22px; text-align: right; color: var(--mut); }
            .bar { flex: 1; display: flex; gap: 2px; height: 24px; }
            .cut { background: var(--acc); color: #fff; border-radius: 3px; font-size: 11px; line-height: 24px;
                   text-align: center; overflow: hidden; white-space: nowrap; min-width: 2px; }
            .rest { background: repeating-linear-gradient(45deg, var(--bad), var(--bad) 4px, transparent 4px, transparent 8px);
                    border: 1px dashed var(--mut); border-radius: 3px; }
            .rest.ok { background: var(--ok); }
            .chips { margin: 2px 0 0 28px; font-size: 12px; }
          </style></head><body>
          <h1>#{esc(title)}</h1>#{button}
          #{body_html}
          </body></html>
        HTML
        if csv
          dlg.add_action_callback('export_csv') do |_ctx|
            path = UI.savepanel('Export CSV', '', csv_name)
            if path
              path += '.csv' unless path.downcase.end_with?('.csv')
              File.open(path, 'wb') { |f| f.write(csv) }
              UI.messagebox("บันทึกแล้ว (saved):\n#{path}")
            end
          end
        end
        dlg.show
        dlg
      end
    end
  end
end
