# frozen_string_literal: true

module ArtK
  module PlantPipe
    # On-screen menu of the Draw Pipe tool (1.22.0): what is changed often
    # while drawing, clicked right in the view instead of the settings
    # window –
    #   * a bar in the view's top-left corner: the pipe being drawn (opens
    #     the menu), 45°, underside (ท้องท่อ), draft line, settings,
    #     the reference library (catalogue) and the BOM / cutting plan;
    #   * the menu, next to the point being drawn from (or under the bar):
    #     pipe kind, size, the user's tags, and – on an open pipe end –
    #     what to put on that end (cap, faucet, blind flange).
    # Pure layout and hit testing in screen pixels; the tool draws it.
    module QuickMenu
      Button = Struct.new(:id, :label, :x, :y, :w, :h, :on, :kind, :tip, :color, keyword_init: true) do
        def hit?(px, py)
          kind != :label && kind != :panel && px >= x && px <= x + w && py >= y && py <= y + h
        end

        def center
          [x + w / 2.0, y + h / 2.0]
        end
      end

      # Pipe kinds offered: [label, catalogue, rating (nil = its default)].
      TYPES = [
        ['PVC 5', 'PVC_TIS17', 'Class 5'], ['PVC 8.5', 'PVC_TIS17', 'Class 8.5'],
        ['PVC 13.5', 'PVC_TIS17', 'Class 13.5'], ['PVC Sch40', 'PVCS40_ASTM', 'SCH40'],
        ['HDPE PN10', 'HDPE_PE100', 'SDR17 PN10'], ['HDPE PN16', 'HDPE_PE100', 'SDR11 PN16'],
        ['HDPE ม้วน', 'HDPEC_PE100', nil], ['GSP', 'GSP_BS1387', 'Medium']
      ].freeze

      # What may go on an open end, in menu order: [type, label].
      ENDINGS = [%w[cap ฝาครอบ], %w[faucet ก๊อกน้ำ], %w[blind หน้าแปลนบอด]].freeze

      PAD = 8
      GAP = 4
      BTN_H = 24
      HEAD_H = 16

      module_function

      def types
        TYPES.select do |_, cat, rating|
          Catalog.keys.include?(cat) && (rating.nil? || Catalog.ratings(cat).include?(rating))
        end
      end

      def rating_of(cat, rating)
        rating || Catalog.get(cat)[:default_rating] || Catalog.ratings(cat).first
      end

      def same_type?(settings, cat, rating)
        settings['catalog'] == cat && settings['rating'] == rating_of(cat, rating)
      end

      # Short name of the pipe being drawn ("PVC 13.5 · 1/2"").
      def type_label(settings)
        t = types.find { |_, cat, rating| same_type?(settings, cat, rating) }
        name = t ? t[0] : "#{Catalog.get(settings['catalog'])&.dig(:material) || settings['catalog']} #{settings['rating']}"
        "#{name} · #{settings['size']}"
      end

      # +settings+ drawing pipe kind +cat+ / +rating+ (the size kept, or the
      # closest that kind has).
      def apply_type(settings, cat, rating)
        Settings.sanitize(settings.merge('catalog' => cat, 'rating' => rating_of(cat, rating),
                                         'size' => Settings.closest_size(cat, settings['size'])))
      end

      def apply_size(settings, size)
        Settings.sanitize(settings.merge('size' => size))
      end

      # What can go on an open end of a pipe of +spec+: [[label, library
      # key or Builder::PARAM_CAP-like 'pp:cap'], ...]. The cap is the
      # library's own for the pipe's fitting family (GI, steel), else one
      # made for the pipe; the faucet in its standard sizes (½"–1"); a blind
      # flange on steel / GI where the library has that size.
      def endings(spec)
        out = []
        cap = library_end('cap', Refs.fitting_families(spec), spec)
        out << ['ฝาครอบ', cap ? cap['key'] : 'pp:cap']
        tap = Refs.items.find { |i| i['type'] == 'faucet' && !i['ports'].empty? }
        out << ['ก๊อกน้ำ', tap['key']] if tap && Refs.sized_item(tap, spec)
        if %w[GSP_BS1387 CS_B36_10 SS_B36_19].include?(spec.catalog_key)
          blind = library_end('blind', %w[flg150 flgpn], spec)
          out << ['หน้าแปลนบอด', blind['key']] if blind
        end
        out
      rescue StandardError
        [['ฝาครอบ', 'pp:cap']]
      end

      def library_end(type, families, spec)
        families.each do |fam|
          it = Refs.items.find do |i|
            i['type'] == type && i['family'] == fam && i['size'] == spec.size && i['size2'].nil? && !i['ports'].empty?
          end
          return it if it
        end
        nil
      end

      # ---- layout ----

      def text_w(label, scale)
        # Thai and Latin glyphs at the 11 px menu font: ~7 px a character
        ((label.to_s.length * 7 + 16) * scale).round
      end

      # The bar in the top-left corner of the view.
      def bar(settings, scale: 1.0)
        x = (PAD * scale).round
        y = (PAD * scale).round
        h = (BTN_H * scale).round
        items = [
          [:menu, "▾ #{type_label(settings)}", false, 'ชนิดท่อ / ขนาด / แท็ก (Tab)'],
          [:snap45, '45°', settings['snap45'], 'ล็อกทิศ 45° ในแปลน'],
          [:bop, 'ท้องท่อ', settings['elevation_ref'] == 'bop', 'จุดที่คลิกบนคาน/พื้น = ท้องท่อ (ปิด = ศูนย์กลางท่อ)'],
          [:draft, 'เส้นดราฟ', settings['draft'], 'วาดเป็นเส้น (เบา) แปลงเป็นโมเดลท่อทีหลัง'],
          [:settings, 'ตั้งค่า', false, 'หน้าต่างตั้งค่าและคำนวณขนาดท่อ'],
          [:library, 'คลังอุปกรณ์', false, 'แคตตาล็อกวาล์ว ข้อต่อ มิเตอร์ ก๊อก – เลือกแล้วชี้ที่ท่อ'],
          [:bom, 'ถอดวัสดุ', false, 'รายการวัสดุ · ตารางตัดท่อ · ใบสรุปสั่งซื้อ']
        ]
        items.map do |id, label, on, tip|
          w = text_w(label, scale)
          b = Button.new(id: [id], label: label, x: x, y: y, w: w, h: h, on: on ? true : false, kind: :button, tip: tip)
          x += w + (GAP * scale).round
          b
        end
      end

      # The menu. +anchor+ = [x, y] screen point it opens beside; +view+ =
      # [width, height]. +endings+ only on an open pipe end, +ended+ when
      # that end already has a part on it.
      def grid(settings, anchor:, view:, scale: 1.0, presets: [], endings: [], ended: false)
        s = scale
        bw = (84 * s).round
        sw = (54 * s).round
        h = (BTN_H * s).round
        g = (GAP * s).round
        hh = (HEAD_H * s).round
        pad = (PAD * s).round
        width = 4 * bw + 3 * g
        rows = []
        add = lambda do |head, list, per, w|
          next if list.empty?

          rows << [:head, head]
          list.each_slice(per) { |sl| rows << [:row, sl, w] }
        end
        add.call('ชนิดท่อ', types.map do |label, cat, rating|
          [[:type, cat, rating_of(cat, rating)], label, same_type?(settings, cat, rating)]
        end, 4, bw)
        sizes = Catalog.sizes(settings['catalog'])
        add.call("ขนาด (#{sizes.size})", sizes.map { |z| [[:size, z], z, z == settings['size']] }, 6, sw)
        add.call('แท็ก (ท่อที่จำไว้)', presets.each_with_index.map do |q, i|
          [[:preset, i], q['name'], q['name'] == settings['tag']]
        end, 3, ((width - 2 * g) / 3.0).floor)
        unless endings.empty?
          ends = endings.map { |label, key| [[:ending, key], label, false] }
          ends << [[:unend], 'ถอดออก', false] if ended
          add.call('ปลายท่อนี้', ends, 4, bw)
        end
        rows << [:done]

        height = pad * 2 + rows.sum { |r| r[0] == :head ? hh + g : h + g } - g
        pw = width + 2 * pad
        x0 = anchor[0] + (18 * s).round
        x0 = anchor[0] - (18 * s).round - pw if x0 + pw > view[0] - 4
        x0 = x0.clamp(4, [view[0] - pw - 4, 4].max)
        y0 = anchor[1] + (18 * s).round
        y0 = y0.clamp(4, [view[1] - height - 4, 4].max)

        out = [Button.new(id: [:panel], label: '', x: x0, y: y0, w: pw, h: height, kind: :panel)]
        y = y0 + pad
        rows.each do |r|
          case r[0]
          when :head
            out << Button.new(id: [:head], label: r[1], x: x0 + pad, y: y, w: width, h: hh, kind: :label)
            y += hh + g
          when :row
            x = x0 + pad
            r[1].each do |id, label, on|
              out << Button.new(id: id, label: label, x: x, y: y, w: r[2], h: h, on: on, kind: :button,
                                tip: tip_for(id, label))
              x += r[2] + g
            end
            y += h + g
          when :done
            out << Button.new(id: [:done], label: '✓ เสร็จ', x: x0 + pad, y: y, w: width, h: h, kind: :button,
                              tip: 'ปิดเมนู แล้ววาดต่อ (Esc / Tab)')
            y += h + g
          end
        end
        out
      end

      def tip_for(id, label)
        case id[0]
        when :type then "วาดเป็นท่อ #{label} (เปลี่ยนกลางเส้น = ใส่ข้อลดตรงจุดนี้)"
        when :size then "ขนาด #{label}"
        when :preset then "แท็ก #{label}: ระบบ วัสดุ ฉนวน สี ตามที่จำไว้"
        when :ending then "ใส่#{label}ที่ปลายท่อนี้"
        when :unend then 'ถอดของที่ปลายท่อนี้ออก'
        end
      end

      # Button under (x, y) or nil; the panel itself swallows the click.
      def hit(buttons, x, y)
        buttons.reverse_each do |b|
          return b if b.hit?(x, y)
        end
        panel = buttons.find { |b| b.kind == :panel && x >= b.x && x <= b.x + b.w && y >= b.y && y <= b.y + b.h }
        panel
      end
    end
  end
end
