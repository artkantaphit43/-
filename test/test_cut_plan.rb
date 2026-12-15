# frozen_string_literal: true

require_relative 'test_helper'

# Pipe cutting plan (ตารางตัดท่อ, 1.22.0): pieces packed into stock lengths
# with the saw kerf, offcuts worth keeping, lengths to buy.
class TestCutPlan < Minitest::Test
  def pipe(len, size: '1/2"', stick: 4.0, svc: 'CW', cat: 'PVC Thai', rating: '13.5')
    { 'type' => 'pipe', 'service' => svc, 'catalog_name' => cat, 'material' => 'PVC', 'size' => size,
      'rating' => rating, 'length_mm' => len, 'stick_m' => stick }
  end

  def test_pieces_share_lengths_with_kerf
    g = CutPlan.plan([pipe(1016), pipe(591), pipe(586), pipe(487), pipe(189), pipe(2456)]).first
    assert_equal 2, g.count
    assert_equal 6, g.pieces
    g.sticks.each do |s|
      cuts = s.cuts.size
      assert_in_delta s.stock, s.used + s.rest + cuts * CutPlan::KERF_MM, CutPlan::KERF_MM + 0.2,
                      'every cut takes 3 mm (the last one may take the rest)'
      assert s.rest >= 0
    end
    assert_in_delta (1016 + 591 + 586 + 487 + 189 + 2456) / 8000.0 * 100, g.efficiency, 0.01
  end

  def test_best_fit_fills_fewest_lengths
    # 3 × 2.6 m + 3 × 1.3 m from 4 m: one 2.6 + one 1.3 per length (3.903 ≤ 4 m)
    recs = [2600, 2600, 2600, 1300, 1300, 1300].map { |l| pipe(l) }
    g = CutPlan.plan(recs).first
    assert_equal 3, g.count
    g.sticks.each { |s| assert_equal [2600.0, 1300.0], s.cuts.sort.reverse }
  end

  def test_piece_taking_the_whole_rest_needs_no_cut
    g = CutPlan.plan([pipe(2000), pipe(1997)]).first
    assert_equal 1, g.count
    assert_in_delta 0.0, g.sticks.first.rest, 1e-6
  end

  def test_longer_than_stock_is_whole_lengths_plus_rest
    g = CutPlan.plan([pipe(9500), pipe(400)]).first
    # 9.5 m = 2 whole 4 m lengths (2 joints) + 1.5 m, which shares with 0.4 m
    assert_equal 3, g.count
    assert_equal 2, g.joins
    assert_equal 2, g.sticks.count(&:whole)
    assert_equal [1500.0, 400.0], g.sticks.reject(&:whole).first.cuts
  end

  def test_exact_multiple_of_stock
    g = CutPlan.plan([pipe(8000)]).first
    assert_equal 2, g.count
    assert_equal 1, g.joins
    assert(g.sticks.all? { |s| s.rest.zero? })
  end

  def test_groups_by_pipe_not_by_service
    recs = [pipe(1000, svc: 'CW'), pipe(1000, svc: 'HW'), pipe(1000, size: '3/4"'), pipe(500, rating: '8.5')]
    plan = CutPlan.plan(recs)
    assert_equal 3, plan.size
    one = plan.find { |g| g.size == '1/2"' && g.rating == '13.5' }
    assert_equal 2, one.pieces
    assert_equal 1, one.count
  end

  def test_reusable_offcut_and_scrap
    g = CutPlan.plan([pipe(3500), pipe(3800)]).first
    rests = g.sticks.map(&:rest).sort
    assert_in_delta 197.0, rests[0], 0.01
    assert_in_delta 497.0, rests[1], 0.01
    assert_in_delta 497.0, g.reusable, 0.01
    assert_in_delta 197.0, g.scrap, 0.01
  end

  def test_ignores_non_pipe_and_draft
    recs = [pipe(1000), { 'type' => 'elbow', 'size' => '1/2"' }, { 'type' => 'draft_pipe', 'length_mm' => 5000 },
            pipe(0), pipe(800, stick: nil)]
    plan = CutPlan.plan(recs)
    assert_equal 1, plan.size
    assert_equal 1, plan.first.pieces
  end

  def test_coil_and_purchase_lines
    recs = [pipe(30_000, size: '63 mm', stick: 100.0, cat: 'HDPE coil', rating: 'PN10'), pipe(45_000, size: '63 mm', stick: 100.0, cat: 'HDPE coil', rating: 'PN10')]
    plan = CutPlan.plan(recs)
    assert_equal [['HDPE coil', '63 mm', 'PN10', 100.0, 1]], CutPlan.purchase(plan)
    rows = CutPlan.csv_rows(plan)
    assert_equal 2, rows.size
    assert_equal '45.0 + 30.0', rows[1][5]
  end
end
