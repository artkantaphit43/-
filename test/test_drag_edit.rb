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
   library commands dialog ref_browser hud pipe_tool stretch_tool].each do |f|
  require File.expand_path("../src/artk_plant_pipe/su/#{f}", __dir__)
end

# Editing by dragging (1.22.0, the user's clip: "วางแล้วอยากย้าย? จับลูกศร
# ลากย้ายได้เลย ไม่ต้องวางใหม่ทั้งเส้น", "SLIDE ON MAIN PIPE", Delete = ลบจุด,
# Shift+Delete = ลบทั้งเส้น).
class TestDragEdit < Minitest::Test
  H = ModelHelpers

  def setup
    @model = Sketchup::Model.new
    Sketchup.active_model = @model
    @view = @model.active_view
    Sketchup::InputPoint.next_vertex = nil
    Sketchup::InputPoint.next_dof = nil
    @settings = Settings.sanitize('service' => 'CW', 'catalog' => 'GSP_BS1387', 'size' => '4"', 'snap45' => true)
  end

  def runs
    Collector.all_runs(@model).map(&:first)
  end

  def cl(run)
    H.get_json(run, 'cl').flatten(1).uniq.map { |p| p.map { |v| v.round(1) } }
  end

  # main 4" along X, a 1" branch up from x = 4000 (with a valve and a cap)
  def main_and_branch
    main, = Builder.create_run(@model, [[[0, 0, 3000], [10_000, 0, 3000]]], @settings)
    hit = Picker.nearest_pipe(@model, [4000, 0, 3000])
    tee = { 'at' => [4000.0, 0.0, 3000.0], 'main_dir' => [1.0, 0.0, 0.0], 'main_catalog' => 'GSP_BS1387',
            'main_size' => '4"', 'main_rating' => 'Medium', 'main_service' => 'CW', 'main_pid' => main.persistent_id }
    refute_nil hit
    branch, = Builder.create_run(@model, [[[4000, 0, 3000], [4000, 2000, 3000]]],
                                 @settings.merge('size' => '1"'), tees: [tee])
    Builder.add_valve(@model, branch, 'ball', [4000, 1000, 3000], [0, 1, 0])
    Builder.add_end_part(@model, branch, Builder::PARAM_CAP, [4000.0, 2000.0, 3000.0], 0.0)
    [main, branch]
  end

  def valve_at(run)
    v = run.entities.find { |e| H.type_of(e) == 'valve' }
    JSON.parse(v.get_attribute(H::DICT, 'at'))
  end

  def end_part_at(run)
    e = run.entities.find { |x| x.get_attribute(H::DICT, 'end_part') }
    e && JSON.parse(e.get_attribute(H::DICT, 'end_part'))['at']
  end

  # ---- branch slid along the main ----

  def test_slide_branch_moves_everything_on_it
    main, branch = main_and_branch
    main_cl = cl(main)
    ok, w = RunEditor.slide_branch(@model, branch, [4000.0, 0.0, 3000.0], [1500.0, 0.0, 0.0])
    assert ok, w.inspect
    assert_equal [[5500.0, 0.0, 3000.0], [5500.0, 2000.0, 3000.0]], cl(branch)
    assert_equal [5500.0, 0.0, 3000.0], H.get_json(branch, 'tees').first['at'].map { |v| v.round(1) }
    assert_equal [5500.0, 1000.0, 3000.0], valve_at(branch).map { |v| v.round(1) }
    assert_equal [5500.0, 2000.0, 3000.0], end_part_at(branch).map { |v| v.round(1) }
    assert_equal main_cl, cl(main), 'the main stays'
    tee = branch.entities.find { |e| H.type_of(e) == 'tee' }
    assert tee, 'the tee is drawn at its new place'
  end

  def test_slide_stays_on_the_main_clear_of_its_ends_and_other_branches
    main, branch = main_and_branch
    refute RunEditor.slide_branch(@model, branch, [4000.0, 0.0, 3000.0], [6500.0, 0.0, 0.0])[0], 'off the main'
    ok, w = RunEditor.slide_branch(@model, branch, [4000.0, 0.0, 3000.0], [5980.0, 0.0, 0.0])
    refute ok
    assert_match(/ชิด/, w.first)
    other, = Builder.create_run(@model, [[[7000, 0, 3000], [7000, -2000, 3000]]], @settings.merge('size' => '1"'),
                                tees: [H.get_json(branch, 'tees').first.merge('at' => [7000.0, 0.0, 3000.0], 'main_dir' => [1.0, 0.0, 0.0])])
    refute_nil other
    ok, w = RunEditor.slide_branch(@model, branch, [4000.0, 0.0, 3000.0], [2950.0, 0.0, 0.0])
    refute ok
    assert_match(/ท่อแยก/, w.first)
    assert_equal [[4000.0, 0.0, 3000.0], [4000.0, 2000.0, 3000.0]], cl(branch), 'nothing moved'
    _ = main
  end

  def test_slide_takes_the_branches_of_the_branch_along
    _main, branch = main_and_branch
    sub_tee = { 'at' => [4000.0, 1500.0, 3000.0], 'main_dir' => [0.0, 1.0, 0.0], 'main_catalog' => 'GSP_BS1387',
                'main_size' => '1"', 'main_rating' => 'Medium', 'main_service' => 'CW', 'main_pid' => branch.persistent_id }
    sub, = Builder.create_run(@model, [[[4000, 1500, 3000], [5000, 1500, 3000]]], @settings.merge('size' => '1/2"'),
                              tees: [sub_tee])
    ok, w = RunEditor.slide_branch(@model, branch, [4000.0, 0.0, 3000.0], [-1000.0, 0.0, 0.0])
    assert ok, w.inspect
    assert_equal [[3000.0, 1500.0, 3000.0], [4000.0, 1500.0, 3000.0]], cl(sub)
    assert_equal [3000.0, 1500.0, 3000.0], H.get_json(sub, 'tees').first['at'].map { |v| v.round(1) }
  end

  def test_stretch_tool_slides_a_branch
    _main, branch = main_and_branch
    t = StretchTool.new
    t.activate
    Sketchup::InputPoint.next_position = H.to_pt([4000, 30, 3000])
    t.onMouseMove(0, 0, 0, @view)
    assert_equal :branch, t.instance_variable_get(:@hover)[:kind]
    t.onLButtonDown(0, 0, 0, @view)
    Sketchup::InputPoint.next_position = H.to_pt([6000, 400, 3100]) # constrained onto the main
    t.onMouseMove(0, 0, 0, @view)
    t.onLButtonDown(0, 0, 0, @view)
    assert_equal [[6000.0, 0.0, 3000.0], [6000.0, 2000.0, 3000.0]], cl(branch)
  end

  # ---- dragging in the Draw Pipe tool ----

  def draw_tool
    H.save_settings(@settings)
    t = PipeTool.new
    t.activate
    t
  end

  def press_drag_release(t, from_mm, to_mm, at: [0, 0], move: [30, 0])
    Sketchup::InputPoint.next_position = H.to_pt(from_mm)
    t.onMouseMove(0, *at, @view)
    t.onLButtonDown(0, *at, @view)
    Sketchup::InputPoint.next_position = H.to_pt(to_mm)
    t.onMouseMove(PipeTool::LBUTTON, at[0] + move[0], at[1] + move[1], @view)
    t.onMouseMove(PipeTool::LBUTTON, at[0] + move[0] + 5, at[1] + move[1], @view)
    t.onLButtonUp(0, at[0] + move[0] + 5, at[1] + move[1], @view)
  end

  def test_drag_an_end_stretches_the_pipe
    run, = Builder.create_run(@model, [[[0, 0, 3000], [3000, 0, 3000]], [[3000, 0, 3000], [3000, 2000, 3000]]], @settings)
    t = draw_tool
    press_drag_release(t, [3000, 2000, 3000], [3100, 3500, 3000])
    assert_equal 1, runs.size, 'no line drawn'
    assert_equal [3000.0, 3500.0, 3000.0], cl(run).last, 'an end moves along its pipe'
    assert_empty t.instance_variable_get(:@points)
  end

  def test_click_without_drag_still_draws
    Builder.create_run(@model, [[[0, 0, 3000], [3000, 0, 3000]]], @settings)
    t = draw_tool
    Sketchup::InputPoint.next_position = H.to_pt([3000, 0, 3000])
    t.onMouseMove(0, 0, 0, @view)
    t.onLButtonDown(0, 0, 0, @view)
    t.onLButtonUp(0, 0, 0, @view)
    Sketchup::InputPoint.next_position = H.to_pt([6000, 0, 3000])
    t.onMouseMove(0, 300, 0, @view)
    t.onLButtonDown(0, 300, 0, @view)
    t.onReturn(@view)
    assert_equal 1, runs.size
    assert_equal 6000.0, cl(runs.first).map(&:first).max, 'continued'
  end

  def test_drag_a_corner_on_its_arrow_moves_along_that_axis
    run, = Builder.create_run(@model, [[[0, 0, 3000], [3000, 0, 3000]], [[3000, 0, 3000], [3000, 2000, 3000]]], @settings)
    t = draw_tool
    Sketchup::InputPoint.next_position = H.to_pt([3000, 0, 3000])
    t.onMouseMove(0, 0, 0, @view)
    g = t.instance_variable_get(:@gizmo)
    assert_equal :node, g[:kind]
    axis, a, b = Gizmo.arrows(@view, g[:world], t.send(:gizmo_axes, g), g[:inner]).find { |ax, _, _| ax == [1.0, 0.0, 0.0] }
    refute_nil axis
    x = (a[0] + b[0]) / 2
    y = (a[1] + b[1]) / 2
    t.onMouseMove(0, x, y, @view)
    assert_equal [1.0, 0.0, 0.0], t.instance_variable_get(:@gizmo_axis)
    t.onLButtonDown(0, x, y, @view)
    assert_empty t.instance_variable_get(:@points), 'an arrow does not start a line'
    Sketchup::InputPoint.next_position = H.to_pt([3800, 900, 3400])
    t.onMouseMove(PipeTool::LBUTTON, x + 40, y, @view)
    t.onLButtonUp(0, x + 40, y, @view)
    assert_equal [[0.0, 0.0, 3000.0], [3800.0, 0.0, 3000.0], [3800.0, 2000.0, 3000.0]], cl(run), 'X only'
  end

  def test_drag_a_branch_point_slides_it
    _main, branch = main_and_branch
    t = draw_tool
    press_drag_release(t, [4000, 20, 3000], [2500, 300, 3000])
    assert_equal [[2500.0, 0.0, 3000.0], [2500.0, 2000.0, 3000.0]], cl(branch)
    assert_equal 2, runs.size
  end

  def test_follow_moves_keeps_square_turns_and_holds_joined_points
    cl = [[[0, 0, 0], [1000, 0, 0]], [[1000, 0, 0], [1000, 1000, 0]], [[1000, 1000, 0], [2000, 1000, 0]],
          [[2000, 1000, 0], [2000, 1000, 800]]]
    moves, held = RunEdit.follow_moves(cl, [1000, 1000, 0], [0, 300, 0])
    got = moves.map { |f, t| [f, t.map(&:round)] }
    # the leg along Y stretches; the X leg beyond goes along, and its riser
    assert_equal [[[1000, 1000, 0], [1000, 1300, 0]], [[2000, 1000, 0], [2000, 1300, 0]],
                  [[2000, 1000, 800], [2000, 1300, 800]]], got
    assert_empty held
    _, held = RunEdit.follow_moves(cl, [1000, 1000, 0], [0, 300, 0], [[2000, 1000, 800]])
    assert_equal [[2000, 1000, 800]], held
  end

  # ---- Delete / Shift+Delete ----

  def hover(t, mm)
    Sketchup::InputPoint.next_position = H.to_pt(mm)
    t.onMouseMove(0, 0, 0, @view)
  end

  def test_delete_a_corner_makes_one_straight
    run, = Builder.create_run(@model, [[[0, 0, 3000], [3000, 0, 3000]], [[3000, 0, 3000], [3000, 3000, 3000]]], @settings)
    Builder.add_valve(@model, run, 'ball', [3000, 2000, 3000], [0, 1, 0])
    t = draw_tool
    hover(t, [3000, 0, 3000])
    t.onKeyDown(PipeTool::DELETE_KEY, 0, 0, @view)
    assert_equal [[0.0, 0.0, 3000.0], [3000.0, 3000.0, 3000.0]], cl(run)
    assert_equal 0, run.entities.count { |e| H.type_of(e) == 'elbow' }
    v = valve_at(run)
    assert_in_delta 0.0, Vec.dist(v, [3000 - 1000 / Math.sqrt(2), 3000 - 1000 / Math.sqrt(2), 3000]), 0.5,
                    'the valve keeps its distance from the end that stayed'
  end

  def test_delete_an_end_drops_its_pipe_and_keeps_the_cap
    run, = Builder.create_run(@model, [[[0, 0, 3000], [3000, 0, 3000]], [[3000, 0, 3000], [3000, 3000, 3000]]], @settings)
    t = draw_tool
    hover(t, [3000, 3000, 3000])
    t.onKeyDown(PipeTool::DELETE_KEY, 0, 0, @view)
    assert_equal [[0.0, 0.0, 3000.0], [3000.0, 0.0, 3000.0]], cl(run)

    Builder.add_end_part(@model, run, Builder::PARAM_CAP, [3000.0, 0.0, 3000.0], 0.0)
    hover(t, [3000, 0, 3000])
    t.onKeyDown(PipeTool::DELETE_KEY, 0, 0, @view)
    assert_nil end_part_at(run), 'Delete on a capped end takes the cap off first'
    assert_equal [[0.0, 0.0, 3000.0], [3000.0, 0.0, 3000.0]], cl(run)
  end

  def test_removing_a_capped_end_pipe_moves_the_cap_to_the_new_end
    run, = Builder.create_run(@model, [[[0, 0, 3000], [3000, 0, 3000]], [[3000, 0, 3000], [3000, 3000, 3000]]], @settings)
    Builder.add_end_part(@model, run, Builder::PARAM_CAP, [3000.0, 3000.0, 3000.0], 0.0)
    ok, w = RunEditor.remove_point(@model, run, [3000.0, 3000.0, 3000.0])
    assert ok, w.inspect
    assert_equal [3000.0, 0.0, 3000.0], end_part_at(run).map { |v| v.round(1) }
  end

  def test_delete_keeps_points_joined_to_other_runs
    _main, branch = main_and_branch
    t = draw_tool
    hover(t, [4000, 10, 3000])
    t.onKeyDown(PipeTool::DELETE_KEY, 0, 0, @view)
    assert_equal [[4000.0, 0.0, 3000.0], [4000.0, 2000.0, 3000.0]], cl(branch)
  end

  def test_shift_delete_removes_the_whole_line
    main, branch = main_and_branch
    t = draw_tool
    hover(t, [8000, 0, 3000])
    t.onKeyDown(CONSTRAIN_MODIFIER_KEY, 0, 0, @view)
    t.onKeyDown(PipeTool::DELETE_KEY, 0, 0, @view)
    t.onKeyUp(CONSTRAIN_MODIFIER_KEY, 0, 0, @view)
    refute main.valid?
    assert_equal [branch], runs
  end

  def test_right_click_menu_offers_the_same
    run, = Builder.create_run(@model, [[[0, 0, 3000], [3000, 0, 3000]], [[3000, 0, 3000], [3000, 3000, 3000]]], @settings)
    t = draw_tool
    hover(t, [3000, 0, 3000])
    menu = Struct.new(:items) do
      def add_item(label, &blk)
        items << [label, blk]
      end
    end.new([])
    t.getMenu(menu, 0, 0, 0, @view)
    labels = menu.items.map(&:first)
    assert_equal ['ลบจุดนี้ (Delete)', 'ลบทั้งเส้น (Shift+Delete)', 'เมนูท่อ (Tab)'], labels
    menu.items.first[1].call
    assert_equal 2, cl(run).size
  end
end
