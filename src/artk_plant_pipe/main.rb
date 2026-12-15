# frozen_string_literal: true

require 'sketchup.rb'
require 'json'

module ArtK
  module PlantPipe
    PLUGIN_ROOT = File.dirname(__FILE__) unless defined?(PLUGIN_ROOT)

    # Pure engineering core (no SketchUp API – unit tested outside SketchUp)
    %w[vec catalog services fittings_data hydraulics network bom supports settings profile run_check clash
       mesh valve_models hdpe parts meter_models refs data_format run_edit cut_plan quick_menu].each do |f|
      require File.join(PLUGIN_ROOT, 'lib', f)
    end
    # SketchUp integration
    %w[model_helpers bop_pick migrate builder ref_models ref_builder support_builder collector run_editor picker hud pipe_tool
       stretch_tool valve_tool support_tool reports library commands dialog ref_browser color_pick_tool api].each do |f|
      require File.join(PLUGIN_ROOT, 'su', f)
    end

    # Optional user catalogue: <plugin folder>/custom_catalog.json
    # (format: docs/custom_catalog.example.json in the source repository).
    begin
      Catalog.load_custom(File.join(PLUGIN_ROOT, 'custom_catalog.json'))
    rescue StandardError => e
      puts "Plant Piping: custom catalogue not loaded – #{e.message}"
    end

    def self.icon(name)
      ext = Sketchup.platform == :platform_win ? 'svg' : nil
      dir = File.join(PLUGIN_ROOT, 'icons')
      return [File.join(dir, "#{name}.svg")] * 2 if ext

      [File.join(dir, "#{name}_16.png"), File.join(dir, "#{name}_24.png")]
    end

    def self.command(name, tip, icon_name = nil, &block)
      cmd = UI::Command.new(name, &block)
      cmd.tooltip = name
      cmd.status_bar_text = tip
      if icon_name
        small, large = icon(icon_name)
        cmd.small_icon = small
        cmd.large_icon = large
      end
      cmd
    end

    unless file_loaded?(__FILE__)
      cmds = {
        settings: command('Settings & Sizing / ตั้งค่า', 'เลือกระบบ วัสดุ ขนาด และคำนวณขนาดท่อ', 'settings') { SettingsDialog.show },
        draw: command('Draw Pipe / วาดท่อ', 'วาดแนวท่อพร้อมข้องอ/Tee อัตโนมัติ – เมนูบนจอเลือกชนิด/ขนาด/ฝาครอบ, ' \
                                            'กดค้างลากจุดท่อเพื่อย้าย', 'draw') { Commands.draw_pipe },
        to_draft: command('To Draft Lines / แปลงเป็นเส้น', 'ท่อที่เลือก (ไม่เลือก = ทั้งหมด) เป็นเส้นดราฟ – เบา แก้แนวเร็ว',
                          'to_draft') { Commands.set_draft(true) },
        to_model: command('To Pipe Model / แปลงเป็นโมเดลท่อ', 'เส้นที่เลือก (ไม่เลือก = ทั้งหมด) เป็นโมเดลท่อเต็ม – ไว้โชว์/ถอดวัสดุ',
                          'to_model') { Commands.set_draft(false) },
        match: command('Match Pipe / ดูดค่าท่อ', 'คลิกท่อที่วาดไว้ แล้ววาดต่อเป็นท่อแบบเดียวกัน (ขนาด วัสดุ ฉนวน สี แท็ก)',
                       'match') { Commands.match_pipe },
        parts: command('Reference Library / คลังอุปกรณ์จริง',
                       'วาล์ว ข้อต่อ มิเตอร์ ก๊อก เกจ จากไฟล์ตัวอย่าง – เลือกแล้วชี้ที่ท่อ ขนาดปรับตามท่อ', 'library') { RefBrowser.show },
        stretch: command('Stretch / Move Pipe / ยืด-ย้ายท่อ', 'คลิกปลายท่อเพื่อยืด/หด หรือมุมท่อเพื่อย้าย – อุปกรณ์บนท่อตามไปเอง',
                         'stretch') { Commands.stretch_tool },
        check: command('Check Pipes / ตรวจท่อ', 'หาท่อที่รูปทรงไม่ตรงกับข้อมูล (ยืด/เลื่อนด้วยเครื่องมือ SketchUp) แล้วซ่อม',
                       'check') { Commands.check_pipes },
        convert: command('Convert Edges to Pipe / แปลงเส้นเป็นท่อ', 'แปลงเส้นที่เลือกเป็นท่อ', 'convert') { Commands.convert_selection },
        rebuild: command('Rebuild Selected Runs / ปรับท่อที่เลือก', 'เปลี่ยนขนาด/วัสดุ/ระบบ ของท่อที่เลือก', 'rebuild') { Commands.rebuild_selection },
        flow: command('Set Design Flow / กำหนดอัตราไหล', 'กำหนดอัตราการไหลออกแบบให้ท่อที่เลือก', 'flow') { Commands.set_design_flow },
        hydraulic: command('Hydraulic Check / ตรวจไฮดรอลิก', 'ตรวจความเร็ว แรงเสียดทาน ความลาด จุดสูง/ต่ำ', 'hydraulic') { Commands.hydraulic_report },
        clash: command('Clash Check / ตรวจการชนกัน', 'ตรวจระยะห่างระหว่างแนวท่อ (รวมฉนวน)', 'clash') { Commands.clash_check },
        bom: command('Bill of Materials / ถอดวัสดุ', 'รายการวัสดุ · ตารางตัดท่อ · ใบสรุปสั่งซื้อ – ส่งออก CSV',
                     'bom') { Commands.bom },
        auto_support: command('Auto Supports / วางซัพพอร์ตอัตโนมัติ', 'วางซัพพอร์ตตามระยะห่างสูงสุดของท่อที่เลือก',
                              'auto_support') { Commands.auto_supports },
        support: command('Support Tool / วางซัพพอร์ต', 'คลิกบนท่อเพื่อวางซัพพอร์ต (Tab เปลี่ยนชนิด)',
                         'support') { Commands.support_tool },
        clear_support: command('Clear Supports / ลบซัพพอร์ต', 'ลบซัพพอร์ตของแนวท่อที่เลือก') { Commands.clear_supports },
        style: command('Technical Line Style / ลายเส้นแบบเทคนิค', 'เส้นขอบดำคม + Profile แบบแบบก่อสร้าง',
                       'style') { Commands.technical_style },
        help: command('Help / วิธีใช้', 'คีย์ลัดและวิธีใช้') { Commands.help },
        diag: command('Diagnostics / ตรวจสอบระบบ', 'ทดสอบการสร้างข้อต่อในเครื่องนี้ และแสดงคำเตือนของแนวท่อ') { Commands.diagnostics }
      }

      menu = UI.menu('Extensions').add_submenu('Plant Piping TH')
      %i[settings draw match to_draft to_model stretch parts convert check].each { |k| menu.add_item(cmds[k]) }
      sync_item = menu.add_item('อ่านความยาวท่อที่ยืดเองอัตโนมัติ (Auto-read stretched pipes)') { Commands.toggle_auto_sync }
      menu.set_validation_proc(sync_item) { AutoSync.enabled? ? MF_CHECKED : MF_UNCHECKED }
      menu.add_separator
      %i[auto_support support clear_support].each { |k| menu.add_item(cmds[k]) }
      sups = menu.add_submenu('Support Type / ชนิดซัพพอร์ต')
      Supports::TYPES.each do |type, info|
        sups.add_item("#{info[:name]} – #{info[:th]}") { Commands.support_tool(type) }
      end
      menu.add_separator
      %i[rebuild flow hydraulic clash bom style].each { |k| menu.add_item(cmds[k]) }
      menu.add_separator
      menu.add_item(cmds[:help])
      menu.add_item(cmds[:diag])

      tb = UI::Toolbar.new('Plant Piping TH')
      %i[settings draw match to_draft to_model stretch parts convert check auto_support support rebuild flow hydraulic clash bom
         style].each do |k|
        tb.add_item(cmds[k])
      end
      tb.get_last_state == TB_NEVER_SHOWN ? tb.show : tb.restore

      UI.add_context_menu_handler do |ctx|
        model = Sketchup.active_model
        runs = ModelHelpers.selected_runs(model)
        edges = model.selection.grep(Sketchup::Edge)
        next if runs.empty? && edges.empty?

        sub = ctx.add_submenu('Plant Piping')
        sub.add_item(cmds[:convert]) unless edges.empty?
        unless runs.empty?
          sub.add_item('วาดท่อแบบนี้ (Draw like this)') { Commands.match_selection } if runs.size == 1
          %i[to_draft to_model].each { |k| sub.add_item(cmds[k]) }
          %i[stretch check rebuild auto_support clear_support flow hydraulic bom].each { |k| sub.add_item(cmds[k]) }
        end
      end

      # drawings from older versions: upgrade their data on open
      Sketchup.add_observer(Migrate::AppObserver.new)
      begin
        Migrate.model(Sketchup.active_model) if Sketchup.active_model
      rescue StandardError => e
        puts "Plant Piping: data upgrade failed – #{e.message}"
      end

      # Pipes stretched with SketchUp's own tools are read back right away.
      AutoSync.attach(Sketchup.active_model)
      Sketchup.add_observer(AutoSync::AppObs.new) if defined?(AutoSync::AppObs)

      file_loaded(__FILE__)
    end
  end
end
