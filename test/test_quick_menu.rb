# frozen_string_literal: true

require_relative 'test_helper'
require_relative 'su_stub'

module ArtK
  module PlantPipe
    PLUGIN_ROOT = File.expand_path('../src/artk_plant_pipe', __dir__) unless defined?(PLUGIN_ROOT)
    VERSION = 'test' unless defined?(VERSION)
  end
end
%w[model_helpers bop_pick migrate builder ref_models ref_builder support_builder collector run_editor picker reports
   library commands dialog ref_browser hud pipe_tool valve_tool support_tool].each do |f|
  require File.expand_path("../src/artk_plant_pipe/su/#{f}", __dir__)
end

# On-screen menu of the Draw Pipe tool (1.22.0, the user's clip of a pipe
# plugin: pick the pipe kind in a little menu by the point and drag on,
# endings on a pipe end, everything in the view).
class TestQuickMenu < Minitest::Test
  H = ModelHelpers

  def setup
    @model = Sketchup::Model.new
    Sketchup.active_model = @model
    @view = @model.active_view
    Sketchup::InputPoint.next_vertex = nil
    Sketchup::InputPoint.next_dof = nil
    Sketchup.write_default(H::PREF, 'presets_b64', nil) if Sketchup.respond_to?(:write_default)
  end

  def tool_with(settings)
    H.save_settings(Settings.sanitize(settings))
    t = PipeTool.new
    t.activate
    t
  end

  def click(tool, mm)
    Sketchup::InputPoint.next_position = H.to_pt(mm)
    tool.onMouseMove(0, 0, 0, @view)
    tool.onLButtonDown(0, 0, 0, @view)
  end

  def buttons(tool)
    tool.send(:hud_buttons, @view)
  end

  def button(tool, *id)
    b = buttons(tool).find { |x| x.id == id }
    assert b, "no button #{id.inspect} in #{buttons(tool).map(&:id).inspect}"
    b
  end

  def press(tool, *id)
    x, y = button(tool, *id).center
    tool.onMouseMove(0, x, y, @view)
    tool.onLButtonDown(0, x, y, @view)
  end

  def runs
    Collector.all_runs(@model).map(&:first)
  end

  def overlap?(a, b)
    a.x < b.x + b.w && b.x < a.x + a.w && a.y < b.y + b.h && b.y < a.y + a.h
  end

  # ---- layout ----

  def test_bar_and_menu_layout
    s = Settings.sanitize('catalog' => 'PVC_TIS17', 'rating' => 'Class 13.5', 'size' => '1/2"')
    bar = QuickMenu.bar(s)
    assert_equal %i[menu snap45 bop draft settings library bom], bar.map { |b| b.id[0] }
    assert_includes bar.first.label, 'PVC 13.5 · 1/2"'
    bar.each_cons(2) { |a, b| refute overlap?(a, b) }

    [[10, 10], [1180, 780], [600, 400]].each do |anchor|
      g = QuickMenu.grid(s, anchor: anchor, view: [1200, 800], presets: [{ 'name' => 'น้ำดี' }],
                            endings: QuickMenu.endings(Settings.spec(s)), ended: true)
      panel = g.first
      assert_equal :panel, panel.kind
      assert panel.x >= 0 && panel.x + panel.w <= 1200, 'menu inside the view'
      clickable = g.select { |b| b.kind == :button }
      clickable.combination(2).each { |a, b| refute overlap?(a, b), "#{a.id} overlaps #{b.id}" }
      clickable.each { |b| assert overlap?(b, panel) }
      assert_equal 8, clickable.count { |b| b.id[0] == :type }
      assert(clickable.any? { |b| b.id == [:size, '1/2"'] && b.on })
      assert(clickable.any? { |b| b.id == [:type, 'PVC_TIS17', 'Class 13.5'] && b.on })
      assert(clickable.any? { |b| b.id == [:unend] })
      assert(clickable.any? { |b| b.id == [:done] })
      # the panel swallows a click between buttons
      assert_equal :panel, QuickMenu.hit(g, panel.x + 2, panel.y + 2).kind
    end
  end

  def test_endings_by_pipe_kind
    pvc = QuickMenu.endings(Catalog.spec('PVC_TIS17', '1/2"', 'Class 13.5'))
    assert_equal [['ฝาครอบ', 'pp:cap'], 'ก๊อกน้ำ'], [pvc[0], pvc[1][0]]
    assert_equal 2, pvc.size
    assert_equal [['ฝาครอบ', 'pp:cap']], QuickMenu.endings(Catalog.spec('PVC_TIS17', '4"', 'Class 8.5')),
                 'no faucet on a 4" pipe'
    gsp = QuickMenu.endings(Catalog.spec('GSP_BS1387', '1"', 'Medium'))
    assert_equal 'piping:gi_thrd/cap/-/1"', gsp[0][1], 'GI pipe: the malleable iron cap of the library'
    assert_equal %w[ฝาครอบ ก๊อกน้ำ หน้าแปลนบอด], gsp.map(&:first)
    assert_equal 'pp:cap', QuickMenu.endings(Catalog.spec('HDPE_PE100', '110 mm', 'SDR11 PN16'))[0][1]
  end

  def test_type_change_keeps_size_or_closest
    s = Settings.sanitize('catalog' => 'PVC_TIS17', 'rating' => 'Class 13.5', 'size' => '1"')
    g = QuickMenu.apply_type(s, 'GSP_BS1387', 'Medium')
    assert_equal %w[GSP_BS1387 Medium 1"], [g['catalog'], g['rating'], g['size']]
    h = QuickMenu.apply_type(s, 'HDPE_PE100', 'SDR17 PN10')
    assert_equal '32 mm', h['size'], '1" → the HDPE size of that bore'
    assert_equal 'SDR11 PN16', QuickMenu.apply_type(s, 'HDPEC_PE100', nil)['rating']
  end

  # ---- in the tool ----

  def test_pick_kind_and_size_before_drawing
    t = tool_with('service' => 'CW', 'catalog' => 'PVC_TIS17', 'rating' => 'Class 13.5', 'size' => '1"')
    press(t, :menu)
    press(t, :type, 'GSP_BS1387', 'Medium')
    press(t, :size, '2"')
    press(t, :done)
    assert_empty buttons(t).select { |b| b.kind == :panel }
    assert_equal %w[GSP_BS1387 2"], H.load_settings.values_at('catalog', 'size'), 'kept for next time'
    click(t, [0, 0, 3000])
    click(t, [4000, 0, 3000])
    t.onReturn(@view)
    assert_equal 1, runs.size
    rs = Builder.run_settings(runs.first)
    assert_equal %w[GSP_BS1387 2" Medium], rs.values_at('catalog', 'size', 'rating')
  end

  def test_change_size_part_way_puts_a_reducer_there
    t = tool_with('service' => 'CW', 'catalog' => 'PVC_TIS17', 'rating' => 'Class 13.5', 'size' => '2"',
                  'snap45' => true)
    click(t, [0, 0, 3000])
    click(t, [4000, 0, 3000])
    t.onKeyUp(9, 0, 0, @view) # Tab opens the menu at the point
    assert(buttons(t).any? { |b| b.kind == :panel })
    press(t, :size, '1"')
    click(t, [7000, 0, 3000])
    t.onReturn(@view)
    assert_equal 2, runs.size
    big = runs.find { |r| Builder.run_settings(r)['size'] == '2"' }
    small = runs.find { |r| Builder.run_settings(r)['size'] == '1"' }
    assert big && small
    assert_equal [[0.0, 0.0, 3000.0], [4000.0, 0.0, 3000.0]], H.get_json(big, 'cl').flatten(1).uniq
    join = H.get_json(small, 'joins', []).first
    assert join, 'the 1" line joins the 2" one with a reducer'
    assert_equal '2"', join['main_size']
    assert_in_delta 4000.0, join['at'][0], 1.0
    assert_equal 1, small.entities.count { |e| H.type_of(e) == 'reducer' }
    assert_in_delta 7000.0, H.get_json(small, 'cl').flatten(1).map { |p| p[0] }.max, 1e-6
  end

  def test_change_kind_on_first_point_of_a_pipe_end
    t = tool_with('service' => 'CW', 'catalog' => 'PVC_TIS17', 'rating' => 'Class 13.5', 'size' => '2"')
    click(t, [0, 0, 3000])
    click(t, [4000, 0, 3000])
    t.onReturn(@view)
    click(t, [4000, 0, 3000]) # on its open end: would continue it
    assert_equal :append, t.instance_variable_get(:@start_link)[:kind]
    press(t, :handle)
    press(t, :size, '1"')
    assert_equal :reduce, t.instance_variable_get(:@start_link)[:kind], 'another size there: a reducer'
    click(t, [4000, 3000, 3000])
    t.onReturn(@view)
    assert_equal 2, runs.size
  end

  def test_cap_and_faucet_on_a_pipe_end
    t = tool_with('service' => 'CW', 'catalog' => 'PVC_TIS17', 'rating' => 'Class 13.5', 'size' => '1/2"')
    click(t, [0, 0, 1000])
    click(t, [3000, 0, 1000])
    t.onReturn(@view)
    run = runs.first
    click(t, [3000, 0, 1000])
    t.onKeyUp(9, 0, 0, @view)
    labels = buttons(t).select { |b| b.id[0] == :ending }.map(&:label)
    assert_equal %w[ฝาครอบ ก๊อกน้ำ], labels
    press(t, :ending, 'pp:cap')
    assert_empty t.instance_variable_get(:@points), 'nothing drawn'
    caps = run.entities.select { |e| e.get_attribute(H::DICT, 'end_part') }
    assert_equal 1, caps.size
    assert_equal 'Cap (ฝาครอบ)', caps.first.get_attribute(H::DICT, 'fitting_desc')
    assert_equal 1, runs.size

    # stays with the end when the pipe is rebuilt, and shows in the BOM
    Builder.rebuild(@model, [run], Builder.run_settings(run))
    assert_equal 1, run.entities.count { |e| e.get_attribute(H::DICT, 'end_part') }
    rows = Bom.aggregate(Collector.records(@model))
    assert(rows.any? { |r| r.description == 'Cap (ฝาครอบ)' && r.qty == 1 })

    # the faucet replaces it (one part per end), "ถอดออก" takes it off
    click(t, [3000, 0, 1000])
    t.onKeyUp(9, 0, 0, @view)
    tap = button(t, :ending, QuickMenu.endings(Builder.run_spec(run))[1][1])
    t.onMouseMove(0, *tap.center, @view)
    t.onLButtonDown(0, *tap.center, @view)
    parts = run.entities.select { |e| e.get_attribute(H::DICT, 'end_part') }
    assert_equal 1, parts.size
    assert_equal 'faucet', parts.first.get_attribute(H::DICT, 'ref_type') || JSON.parse(parts.first.get_attribute(H::DICT, 'end_part'))['key'][/faucet/]
    click(t, [3000, 0, 1000])
    t.onKeyUp(9, 0, 0, @view)
    press(t, :unend)
    assert_equal 0, run.entities.count { |e| e.get_attribute(H::DICT, 'end_part') }
  end

  def test_gi_end_gets_the_library_cap
    t = tool_with('service' => 'CW', 'catalog' => 'GSP_BS1387', 'size' => '1"')
    click(t, [0, 0, 1000])
    click(t, [2000, 0, 1000])
    t.onReturn(@view)
    click(t, [2000, 0, 1000])
    t.onKeyUp(9, 0, 0, @view)
    press(t, :ending, 'piping:gi_thrd/cap/-/1"')
    rec = JSON.parse(runs.first.entities.find { |e| e.get_attribute(H::DICT, 'end_part') }.get_attribute(H::DICT, 'end_part'))
    assert_equal 'piping:gi_thrd/cap/-/1"', rec['key']
    assert_in_delta 2000.0, rec['at'][0], 1e-6
  end

  def test_toggles_in_the_bar
    t = tool_with('service' => 'CW', 'snap45' => true, 'elevation_ref' => 'cl', 'draft' => false)
    press(t, :snap45)
    press(t, :bop)
    press(t, :draft)
    s = H.load_settings
    assert_equal [false, 'bop', true], s.values_at('snap45', 'elevation_ref', 'draft')
    assert(button(t, :bop).on)
    press(t, :bop)
    assert_equal 'cl', H.load_settings['elevation_ref']
  end

  def test_menu_clicks_never_draw_or_finish
    t = tool_with('service' => 'CW', 'catalog' => 'PVC_TIS17', 'rating' => 'Class 13.5', 'size' => '1"')
    click(t, [0, 0, 0])
    t.onKeyUp(9, 0, 0, @view)
    b = button(t, :size, '1"')
    t.onMouseMove(0, *b.center, @view)
    t.onLButtonDown(0, *b.center, @view)
    t.onLButtonDoubleClick(0, *b.center, @view) # a quick second click
    assert_empty runs, 'a double click on the menu does not finish the line'
    assert_equal 1, t.instance_variable_get(:@points).size
    panel = buttons(t).find { |x| x.kind == :panel }
    t.onLButtonDown(0, panel.x + 1, panel.y + 1, @view)
    assert_equal 1, t.instance_variable_get(:@points).size, 'the panel swallows clicks'
    # Esc closes the menu, the line stays
    t.onCancel(0, @view)
    assert_empty buttons(t).select { |x| x.kind == :panel }
    assert_equal 1, t.instance_variable_get(:@points).size
    # a click in the model goes on drawing (and closes the menu)
    t.onKeyUp(9, 0, 0, @view)
    click(t, [3000, 0, 0])
    assert_empty buttons(t).select { |x| x.kind == :panel }
    t.onReturn(@view)
    assert_equal 1, runs.size
  end

  # SketchUp on macOS sends no key-down for Tab; Windows sends both.
  # Tab acts once, on key-up, and its key-down is swallowed.
  def test_tab_works_on_key_up_and_only_once
    t = tool_with('service' => 'CW', 'catalog' => 'PVC_TIS17', 'size' => '1"')
    assert_equal true, t.onKeyDown(9, 0, 0, @view)
    refute(buttons(t).any? { |b| b.kind == :panel }, 'key-down alone does nothing')
    t.onKeyUp(9, 0, 0, @view)
    assert(buttons(t).any? { |b| b.kind == :panel }, 'key-up opens the menu')
    t.onKeyDown(9, 0, 0, @view)
    t.onKeyUp(9, 0, 0, @view)
    refute(buttons(t).any? { |b| b.kind == :panel }, 'a full press toggles it once')

    H.save_settings(H.load_settings.merge('valve_type' => 'gate', 'support_type' => 'clevis'))
    [[ValveTool.new, 'gate'], [SupportTool.new, 'clevis']].each do |tool, first|
      tool.activate
      assert_equal true, tool.onKeyDown(9, 0, 0, @view)
      assert_equal first, tool.instance_variable_get(:@type)
      assert_equal true, tool.onKeyUp(9, 0, 0, @view)
      refute_equal first, tool.instance_variable_get(:@type)
      assert_equal false, tool.onKeyDown(65, 0, 0, @view)
    end
  end

  def test_draw_shows_the_bar
    t = tool_with('service' => 'CW', 'catalog' => 'PVC_TIS17', 'rating' => 'Class 8.5', 'size' => '3/4"')
    t.draw(@view)
    texts = @view.texts.map { |x| x[1] }
    assert(texts.any? { |s| s.include?('PVC 8.5 · 3/4"') })
    %w[45° ท้องท่อ ตั้งค่า คลังอุปกรณ์ ถอดวัสดุ].each { |w| assert_includes texts, w }
    assert(@view.drawn.any? { |d| d[0] == :draw2d && d[1] == GL_QUADS })
  end
end
