# frozen_string_literal: true

module ArtK
  module PlantPipe
    # Interactive tool: click the centreline points of a pipe run.
    #
    #   Click            – add a point (first click on an existing pipe makes
    #                      a branch tee; on a run's open end continues it)
    #   Type a length    – exact length along the current direction (VCB);
    #                      for sloped drains the length is the plan length
    #   → / ← / ↑        – lock to red / green / blue axis, ↓ unlocks
    #   Shift (hold)     – lock the current direction
    #   Backspace        – remove the last point
    #   Double-click / Enter – finish the run,  Esc – cancel
    #   Tab / ▾ / the bar – on-screen menu (QuickMenu, 1.22.0): pipe kind,
    #                      size, tags; part-way = a reducer there; on a
    #                      pipe end: cap / faucet / blind flange
    #   Drag a pipe point – move it (an end along its pipe, a corner, a
    #                      branch along the main pipe), 1.22.0
    #
    # Design aids
    # * 45° snapping in plan (standard 90°/45° fittings only) and clean
    #   vertical risers, unless you snap to an existing point.
    # * Gravity services get their fall applied automatically on level
    #   segments, in the direction you draw (= flow direction).
    # * Elevation reference "BOP": a point picked on the model's geometry
    #   (a face, an edge or an endpoint – beam top, floor, a line drawn at
    #   the level) is the underside of the pipe (of its insulation, when
    #   insulated), so the pipe sits on it; picks on our own pipes stay
    #   centreline points.
    class PipeTool
      H = ModelHelpers
      LBUTTON = defined?(MK_LBUTTON) ? MK_LBUTTON : 1
      DELETE_KEY = defined?(VK_DELETE) ? VK_DELETE : 46
      TAB_KEY = 9
      DRAG_PX = 6

      class << self
        attr_accessor :active
      end

      def activate
        @model = Sketchup.active_model
        RunEditor.sync_context(@model) if defined?(RunEditor)
        @ip = Sketchup::InputPoint.new
        @anchor = Sketchup::InputPoint.new
        load_settings
        reset_state
        self.class.active = self
        update_status
      end

      def deactivate(view)
        self.class.active = nil
        view.invalidate
      end

      def resume(view)
        load_settings
        update_status
        view.invalidate
      end

      # Called by the settings dialog when settings change.
      def reload_settings
        load_settings
        update_status
        @model.active_view.invalidate
      end

      def onCancel(reason, view)
        if @dragger
          @dragger = nil
          reset_state
          return view.invalidate
        end
        if @menu && reason.zero?
          @menu = nil
          return view.invalidate
        end
        reset_state
        update_status
        view.invalidate
      end

      def enableVCB?
        true
      end

      def onMouseMove(flags, x, y, view)
        # dragging a pipe point (pressed on it and moved, 1.22.0)
        return @dragger.onMouseMove(flags, x, y, view) if @dragger
        return begin_drag(flags, x, y, view) if drag_started?(flags, x, y)

        # the on-screen menu (QuickMenu) takes the mouse over it
        @hud = hud_buttons(view)
        if (@hud_hover = QuickMenu.hit(@hud, x, y))
          view.tooltip = @hud_hover.tip.to_s
          return view.invalidate
        end
        # on an arrow of the point's axes: that point stays picked
        if @points.empty? && @gizmo && (@gizmo_axis = Gizmo.pick(view, @gizmo[:world], gizmo_axes(@gizmo), x, y,
                                                                    inner: @gizmo[:inner].to_f))
          view.tooltip = 'ลากลูกศรเพื่อย้ายตามแกนนี้ (drag along this axis)'
          return view.invalidate
        end
        if @points.empty?
          @ip.pick(view, x, y)
        else
          @ip.pick(view, x, y, @anchor)
        end
        # BOP: what lies under the cursor, to tell a pick on the beam from
        # a point inferred in the air above it
        @picks = BopPick.on?(@settings) ? BopPick.under(view, x, y) : []
        @cursor = @ip.valid? ? constrain(@ip) : nil
        @hover = nil
        if @cursor && @points.empty?
          @hover = link_at(@cursor)
        elsif @cursor && (@hover = end_target(H.from_pt(@ip.position)))
          @cursor = @hover[:point] # snap to the Center of that pipe end
        end
        @gizmo = @points.empty? && @ip.valid? ? drag_point(H.from_pt(@ip.position)) : nil
        view.tooltip = hover_tip || @ip.tooltip
        update_vcb
        view.invalidate
      end

      def onLButtonUp(_flags, _x, _y, view)
        @press = nil
        return unless @dragger

        d = @dragger
        @dragger = nil
        d.release
        reset_state
        update_status
        view.invalidate
      end

      def onLButtonDown(_flags, x, y, view)
        @hud ||= hud_buttons(view)
        if (b = QuickMenu.hit(@hud, x, y))
          hud_click(b, view)
          return view.invalidate
        end
        @menu = nil # a click in the model closes the menu
        if @points.empty? && @gizmo && @gizmo_axis
          # an arrow is for dragging the point along it, not a start
          @press = { x: x, y: y, hit: @gizmo, axis: @gizmo_axis }
          return view.invalidate
        end
        return unless @cursor

        if @points.empty?
          @press = { x: x, y: y, hit: @gizmo, axis: nil }
          start_run(@cursor)
        else
          return if Vec.dist(@cursor, @points.last) < 1.0

          if @hover && @hover[:kind] == :end
            @points << @hover[:point]
            @end_link = @hover
            return finish(view)
          end
          link = link_at(@cursor, exclude_run: @start_link && @start_link[:run])
          if link && %i[tee node].include?(link[:kind])
            @points << link[:point]
            @end_link = link
            return finish(view)
          end
          @points << (link ? link[:point] : @cursor)
        end
        set_anchor
        update_status
        view.invalidate
      end

      def onLButtonDoubleClick(_flags, x, y, view)
        # a second quick click on the menu is a click on it, not "finish"
        if (b = QuickMenu.hit(@hud || [], x, y))
          hud_click(b, view)
          return view.invalidate
        end
        finish(view)
      end

      def onReturn(view)
        finish(view)
      end

      def onUserText(text, view)
        return @dragger.onUserText(text, view) if @dragger
        return if @points.empty? || @cursor.nil?

        len = begin
          text.to_l.to_f * H::MM_PER_INCH
        rescue ArgumentError
          UI.beep
          Sketchup.status_text = "ความยาวไม่ถูกต้อง (invalid length): #{text}"
          return
        end
        return if len <= 0

        last = @points.last
        d = Vec.sub(@cursor, last)
        h = Math.hypot(d[0], d[1])
        pt =
          if gravity? && h >= 1.0 && d[2].abs < h
            # plan length for sloped drains
            u = [d[0] / h, d[1] / h, 0.0]
            p = Vec.add(last, Vec.scale(u, len))
            p[2] = last[2] - len * slope_ratio
            p
          elsif Vec.length(d) >= 1e-6
            Vec.add(last, Vec.scale(Vec.unit(d), len))
          end
        return unless pt

        @points << pt
        set_anchor
        update_status
        view.invalidate
      end

      def onKeyDown(key, repeat, flags, view)
        return @dragger.onKeyDown(key, repeat, flags, view) if @dragger

        @shift_down = true if key == CONSTRAIN_MODIFIER_KEY
        case key
        when DELETE_KEY then delete_here(view)
        when VK_RIGHT then toggle_axis([1.0, 0.0, 0.0])
        when VK_LEFT then toggle_axis([0.0, 1.0, 0.0])
        when VK_UP then toggle_axis([0.0, 0.0, 1.0])
        when VK_DOWN then @axis = nil
        when CONSTRAIN_MODIFIER_KEY
          if @cursor && !@points.empty? && Vec.dist(@cursor, @points.last) > 1.0
            @axis = Vec.unit(Vec.sub(@cursor, @points.last))
            @shift_lock = true
          end
        when TAB_KEY then return true # the menu opens on key-up (onKeyUp)
        when 8 # Backspace
          @points.pop
          @start_link = nil if @points.empty?
          set_anchor unless @points.empty?
        else
          return false
        end
        update_status
        view.invalidate
        true
      end

      # Tab acts on key-up: SketchUp on macOS sends tools no key-down for
      # Tab, and SketchUp 2026 moves the focus out of the Measurements box
      # on it – so the key-down is only swallowed.
      def onKeyUp(key, _repeat, _flags, view)
        if key == TAB_KEY # the menu (pipe kind / size / tag / pipe end)
          toggle_menu(view) unless @dragger
          update_status
          view.invalidate
          return true
        end
        @shift_down = false if key == CONSTRAIN_MODIFIER_KEY
        return false unless key == CONSTRAIN_MODIFIER_KEY && @shift_lock

        @axis = nil
        @shift_lock = false
        view.invalidate
        true
      end

      def draw(view)
        @ip.draw(view) if @ip.valid? && @ip.display?
        pts = @points.map { |p| H.to_pt(p) }
        pts << H.to_pt(@cursor) if @cursor && !@points.empty?
        color = Sketchup::Color.new(*(Settings.rgb(@settings['pipe_color']) ||
                                      Services.color(@settings['service'], @settings['color_scheme'])))
        if pts.size >= 2
          view.line_stipple = ''
          view.line_width = 4
          view.drawing_color = color
          view.draw(GL_LINE_STRIP, pts[0..-2]) if pts.size > 2
          view.line_stipple = @axis ? '' : '-'
          view.drawing_color = axis_color || color
          view.draw(GL_LINES, pts[-2], pts[-1])
          view.line_stipple = ''
        end
        view.draw_points(pts, 8, 2, color) unless pts.empty?
        if @hover
          view.draw_points([H.to_pt(@hover[:point])], 14, 4, Sketchup::Color.new(255, 140, 0))
        end
        draw_readout(view)
        if @dragger
          @dragger.draw(view)
        elsif @gizmo && @points.empty?
          Gizmo.draw(view, @gizmo[:world], gizmo_axes(@gizmo), active: @gizmo_axis, inner: @gizmo[:inner].to_f)
        end
        @hud = hud_buttons(view)
        Hud.draw(view, @hud, hover: @hud_hover)
      end

      def getExtents
        bb = Geom::BoundingBox.new
        @points.each { |p| bb.add(H.to_pt(p)) }
        bb.add(H.to_pt(@cursor)) if @cursor
        bb
      end

      private

      def load_settings
        @settings = H.load_settings
        @spec = Settings.spec(@settings)
        return unless @start_link && %i[append node].include?(@start_link[:kind])

        # Continuing a run keeps that run's own size & service.
        @settings = Builder.run_settings(@start_link[:run]).merge(
          'snap45' => @settings['snap45'], 'elevation_ref' => @settings['elevation_ref'],
          'slope_pct' => @settings['slope_pct'], 'color_scheme' => @settings['color_scheme']
        )
        @spec = Settings.spec(@settings)
      end

      def reset_state
        @points = []
        @cursor = nil
        @axis = nil
        @shift_lock = false
        @start_link = nil
        @end_link = nil
        @warn_end = nil
        @hover = nil
        @rest = nil
        @bop_base = nil
        @start_raw = nil
        @menu = nil
        @press = nil
        @gizmo = nil
        @gizmo_axis = nil
        @ip.clear
        @anchor.clear
        load_settings
      end

      def set_anchor
        @anchor = Sketchup::InputPoint.new(H.to_pt(@points.last))
      end

      def gravity?
        Services.gravity?(@settings['service']) && @settings['slope_pct'].to_f.positive?
      end

      def slope_ratio
        @settings['slope_pct'].to_f / 100.0
      end

      def toggle_axis(axis)
        @axis = @axis == axis ? nil : axis
        @shift_lock = false
      end

      def axis_color
        return nil unless @axis

        case @axis
        when [1.0, 0.0, 0.0] then Sketchup::Color.new(255, 0, 0)
        when [0.0, 1.0, 0.0] then Sketchup::Color.new(0, 170, 0)
        when [0.0, 0.0, 1.0] then Sketchup::Color.new(0, 0, 255)
        else Sketchup::Color.new(255, 0, 255)
        end
      end

      # ---------- point constraints ----------

      def constrain(ip)
        raw = H.from_pt(ip.position)
        @own = own_snap?(ip)
        @bop = false
        if (@rest = support_rest(ip, raw))
          lift = @spec.od / 2.0 + (@rest[:bare] ? 0.0 : @settings['insulation_mm'].to_f)
          raw = [*(@rest[:point] || raw)[0, 2], @rest[:z] + lift]
        elsif (@bop = bop_offset?(ip))
          raw[2] += bop_lift
        end
        return raw if @points.empty?

        pt = follow(ip, raw)
        # kept level with the last point (45° tidy-up / axis / fall): the
        # underside is not on what you point at – the readout says so
        @bop &&= (pt[2] - raw[2]).abs < 0.5
        pt
      end

      def follow(ip, raw)
        last = @points.last
        return Vec.add(last, Vec.scale(@axis, Vec.dot(Vec.sub(raw, last), @axis))).then { |p| apply_slope(last, p) } if @axis
        # a snapped point is the user's own geometry – used as it is, for
        # every service (no 45° tidy-up, no automatic drain fall)
        return raw if hard_snap?(ip)

        apply_slope(last, @settings['snap45'] ? snap45(last, raw) : raw)
      end

      # A point the user snapped to (endpoint, edge, guide line or guide
      # point, intersection, axis) is used exactly – the 45° lock and the
      # drain fall only tidy free cursor positions.
      def hard_snap?(ip)
        !ip.vertex.nil? || ip.degrees_of_freedom <= 1
      end

      # Picked on another extension's support (Steel Supports TH – its
      # steel or guide): the pipe lies on it ({ z:, bare:, name: } or nil).
      # The path may be empty (a guide snapped by inference): the hook
      # then goes by the point.
      def support_rest(ip, raw)
        return nil if SupportBuilder::RESTS.empty?

        path = ip.respond_to?(:instance_path) ? ip.instance_path.to_a : []
        rest = SupportBuilder.rest_at(@model, path, raw, { od: @spec.od, ins: @settings['insulation_mm'].to_f })
        # your own point: a support may lift the pipe onto itself there,
        # not move it along or across
        return nil if rest && @own && rest[:point] && Math.hypot(rest[:point][0] - raw[0], rest[:point][1] - raw[1]) > 1.0

        rest
      rescue StandardError
        nil
      end

      # Another extension's support (its steel / guides) – not your own.
      SUPPORT_DICTS = %w[ArtK_SteelSupport].freeze

      # Snapped on your own geometry – an endpoint, intersection, guide
      # point (not a pipe of ours, not a support): the point you meant, as
      # it is (1.17.1 – the start jumped onto a pipe beside it).
      def own_snap?(ip)
        return false if ip.vertex.nil? && ip.degrees_of_freedom != 0

        path = ip.respond_to?(:instance_path) ? ip.instance_path.to_a : []
        path.none? do |e|
          e.respond_to?(:get_attribute) &&
            (H.type_of(e) || SUPPORT_DICTS.any? { |d| e.respond_to?(:attribute_dictionary) && e.attribute_dictionary(d) })
        end
      rescue StandardError
        false
      end

      # BOP (ท้องท่อ): the pick lies on the model's geometry that gives a
      # level – a beam's corner / edge / top face, a floor, a guide, the
      # ground – not on one of our pipes (BopPick, 1.21.2). Before, any
      # face SketchUp reported counted, so a point inferred in the air
      # above a beam was lifted again, and guides / the ground never were.
      def bop_offset?(ip)
        BopPick.on?(@settings) && BopPick.picked?(ip, @picks || [], @model)
      end

      # Centre above the picked underside: half the OD plus the insulation
      # (the insulation's underside rests on the steel) – the pipe kind's
      # own OD, whichever is drawn.
      def bop_lift
        @bop_base || BopPick.lift(@spec, @settings)
      end

      # Half OD + insulation of an existing run (how high its centre sits
      # above what it rests on).
      def run_lift(run)
        rs = Builder.run_settings(run)
        BopPick.lift(Settings.spec(rs), rs)
      end

      def snap45(last, raw)
        d = Vec.sub(raw, last)
        h = Math.hypot(d[0], d[1])
        return [last[0], last[1], raw[2]] if d[2].abs > h # riser

        step = Math::PI / 4.0
        a = (Math.atan2(d[1], d[0]) / step).round * step
        u = [Math.cos(a), Math.sin(a)]
        len = d[0] * u[0] + d[1] * u[1]
        [last[0] + u[0] * len, last[1] + u[1] * len, last[2]]
      end

      def apply_slope(last, pt)
        return pt unless gravity?

        d = Vec.sub(pt, last)
        h = Math.hypot(d[0], d[1])
        return pt if h < 1.0 || d[2].abs >= 1.0 # only level segments get the fall

        [pt[0], pt[1], last[2] - h * slope_ratio]
      end

      # ---------- links to existing runs ----------

      def detect_link(pt, exclude_run: nil)
        unless exclude_run
          e = Picker.run_end(@model, pt)
          return { kind: :append, run: e[:run], tr: e[:tr], point: e[:world] } if e
        end
        n = Picker.run_node(@model, pt, exclude_run: exclude_run)
        return { kind: :node, run: n[:run], tr: n[:tr], point: n[:world], arms: n[:arms] } if n

        hit = Picker.nearest_pipe(@model, pt, exclude_run: exclude_run)
        return nil unless hit

        { kind: :tee, hit: hit, point: hit[:proj] }
      end

      # What a pipe started / ended at +pt+ joins – your own snapped point
      # only one right there, not a pipe beside it (1.17.1).
      def link_at(pt, exclude_run: nil)
        link = detect_link(pt, exclude_run: exclude_run)
        # a pick on the beam (BOP) is where the pipe goes, not a branch off
        # the pipe lying beside it on the rack
        link && (@own || @bop) && Vec.dist(link[:point], pt) > 2.0 ? nil : link
      end

      # Open pipe end (its Center) under the cursor while drawing, other
      # than the end this line started from.
      def end_target(raw)
        e = Picker.run_end(@model, raw) or return nil
        return nil if Vec.dist(e[:world], @points.first) < 1.0 || Vec.dist(e[:world], @points.last) < 1.0
        return nil if @start_link && Vec.dist(e[:world], @start_link[:point]) < 1.0

        { kind: :end, run: e[:run], tr: e[:tr], point: e[:world] }
      end

      def hover_tip
        return "วางบนซัพพอร์ต #{@rest[:name]} (on the support)" if @rest && !@hover && @cursor
        return nil unless @hover

        if @hover[:kind] == :end
          "Center – ต่อเข้าปลายท่อ #{@hover[:run].name}"
        elsif @hover[:kind] == :append
          rs = Builder.run_settings(@hover[:run])
          if same_spec?(rs)
            "ต่อท่อ (continue) #{@hover[:run].name} · คลิกแล้ว ▾/Tab = ฝาครอบ ก๊อก หรือเปลี่ยนขนาด"
          else
            "ต่อท่อ + Reducer #{rs['size']} → #{@spec.size} (new run)"
          end
        elsif @hover[:kind] == :node
          rs = Builder.run_settings(@hover[:run])
          kind = @hover[:arms] >= 3 ? 'สี่ทาง (cross)' : 'สามทาง (tee)'
          if same_spec?(rs)
            "แยกจากข้อต่อ → #{kind} #{@hover[:run].name}"
          else
            "แยกจากข้อต่อ → #{kind} + Reducer #{rs['size']} → #{@spec.size}"
          end
        else
          "แยกท่อด้วย Tee (branch from) #{@hover[:hit][:run].name}"
        end
      end

      def start_run(pt)
        @bop_base = nil
        @start_raw = pt
        link = link_at(pt)
        if link
          # A different size/material selected → reducer + new run;
          # the same spec → simply continue the existing run.
          if %i[append node].include?(link[:kind]) && !same_spec?(Builder.run_settings(link[:run]))
            link[:kind] = :reduce if link[:kind] == :append
            link[:kind] = :node_reduce if link[:kind] == :node
          end
          @start_link = link
          pt = link[:point]
          load_settings if %i[append node].include?(link[:kind])
          pt = bop_start(link, pt) if BopPick.on?(@settings)
        end
        @points << pt
      end

      # BOP, a line starting on a pipe of another size (1.21.2 – before, the
      # next point on the beam was lifted for the new size while the start
      # sat on the old pipe's centre, so the line stepped a few cm there:
      # a short slope or two elbows):
      # * a branch off a main: the main's centre is the line's level (a
      #   reducing tee, the branch level with the main);
      # * continuing an end / a fitting at another size: the new pipe rests
      #   on the beam like the old one – its centre a step up / down,
      #   taken by an eccentric reducer flat on the bottom.
      def bop_start(link, pt)
        case link[:kind]
        when :tee
          @bop_base = run_lift(link[:hit][:run])
          pt
        when :reduce, :node_reduce
          rise = BopPick.lift(@spec, @settings) - run_lift(link[:run])
          rise.abs < 0.05 ? pt : [pt[0], pt[1], pt[2] + rise]
        else
          pt
        end
      end

      def same_spec?(rs)
        %w[catalog size rating].all? { |k| rs[k] == @settings[k] }
      end

      # Direction (world) in which run +run+ leaves its open end +p_world+.
      def end_direction(run, tr, p_world)
        inv = tr.inverse
        pl = H.transform_mm(inv, p_world)
        seg = H.get_json(run, 'cl', []).find { |a, b| Vec.dist(a, pl) <= 1.0 || Vec.dist(b, pl) <= 1.0 }
        return nil unless seg

        other = Vec.dist(seg[0], pl) <= 1.0 ? seg[1] : seg[0]
        Vec.unit(H.from_vec(H.to_vec(Vec.sub(pl, other)).transform(tr)))
      end

      # Continue run A at another size: if the new line turns, A first gets a
      # short leg in the new direction (so A's own elbow is made), then a
      # reducer in line, then the new run.
      #
      # From a corner / junction of run A (stub: true) A gets a short branch
      # leg first (its elbow becomes a tee), then the reducer and new run.
      def finish_with_reducer(segs, stub: false)
        run = @start_link[:run]
        tr = @start_link[:tr]
        base = @start_link[:point] # run A's end / fitting (its centre)
        rise = eccentric_rise(segs.first[1], base)
        p0 = Vec.add(base, rise)
        d1 = Vec.unit(Vec.sub(segs.first[1], p0))
        dir_a = end_direction(run, tr, base) || d1
        ang = stub ? Math::PI / 2 : Vec.angle(dir_a, d1)
        raise 'ท่อย้อนกลับทางเดิม (line folds back)' if ang > 179.0 * Math::PI / 180

        spec_a = Builder.run_spec(run)
        q = base
        @model.start_operation('Plant Piping: Reducer + New Run', true)
        warnings = []
        if ang > 0.5 * Math::PI / 180
          leg = stub ? stub_length(run) : Builder.elbow_take_for(spec_a, Builder.run_settings(run), ang * 180.0 / Math::PI) + 1.0
          q = Vec.add(base, Vec.scale(d1, leg))
          inv_a = tr.inverse
          warnings.concat(Builder.extend_run(@model, run, [[H.transform_mm(inv_a, base), H.transform_mm(inv_a, q)]],
                                             op: false))
        end
        main_end = q
        q = Vec.add(q, rise) # the new run starts here (eccentric: off A's centre)
        segs = [[q, segs.first[1]]] + segs[1..]
        len = Builder.join_length(spec_a, @spec, main_joint: Builder.run_settings(run)['hdpe_joint'],
                                                 joint: @settings['hdpe_joint'])
        raise "ช่วงแรกสั้นเกินไปสำหรับ Reducer (first segment shorter than #{len.round} mm)" if Vec.dist(*segs.first) <= len

        inv = H.edit_transform(@model).inverse
        a = H.attrs(run)
        join = { 'at' => H.transform_mm(inv, q), 'dir' => Vec.unit(H.from_vec(H.to_vec(d1).transform(inv))),
                 'main_catalog' => a['catalog'], 'main_size' => a['size'], 'main_rating' => a['rating'],
                 'main_service' => a['service'], 'main_pid' => run.persistent_id,
                 'main_joint' => Builder.run_settings(run)['hdpe_joint'] }
        if Vec.length(rise) >= 0.05
          join['main_off'] = Vec.sub(H.transform_mm(inv, main_end), join['at'])
          join['eccentric'] = 'fob'
        end
        local = segs.map { |x, y| [H.transform_mm(inv, x), H.transform_mm(inv, y)] }
        new_run, w = Builder.create_run(@model, local, @settings, joins: [join], op: false)
        @model.commit_operation
        adapt_supports(new_run)
        warnings + w
      rescue StandardError
        @model.abort_operation
        raise
      end

      # BOP: the step of the centre where a pipe of another size continues
      # run A along the beam, both resting on it (eccentric reducer, flat
      # on the bottom) – when the line's first segment runs level at the
      # new pipe's own underside. A line going straight up / down from
      # there keeps A's centre (a concentric reducer).
      def eccentric_rise(first, base)
        none = [0.0, 0.0, 0.0]
        return none unless BopPick.on?(@settings)

        want = BopPick.lift(@spec, @settings) - run_lift(@start_link[:run])
        return none if want.abs < 0.05
        return none if ((first[2] - base[2]) - want).abs > 1.0
        return none if Math.hypot(first[0] - base[0], first[1] - base[1]) < 1.0

        [0.0, 0.0, want]
      end

      # Branch leg of run A out of its new tee: the tee's branch outlet plus a
      # little pipe for the reducer to start on.
      def stub_length(run)
        spec = Builder.run_spec(run)
        rs = Builder.run_settings(run)
        c = Builder.tee_c_for(spec, rs)
        tee = Builder.refs_enabled?(rs) && Builder.ref_tee(spec)
        c = [c, Vec.length(tee['ports'][2]['p'])].max if tee
        c + 20.0
      end

      def tee_record(hit, at_world, inv)
        a = hit[:attrs]
        { 'at' => H.transform_mm(inv, at_world),
          'main_dir' => Vec.unit(H.from_vec(H.to_vec(hit[:dir]).transform(inv))),
          'main_catalog' => a['catalog'], 'main_size' => a['size'], 'main_rating' => a['rating'],
          'main_service' => a['service'], 'main_pid' => hit[:run].persistent_id,
          'main_color' => Builder.run_settings(hit[:run])['pipe_color'],
          'main_joint' => Builder.run_settings(hit[:run])['hdpe_joint'] }
      end

      # A branch must leave the main pipe at a real angle.
      def valid_branch?(hit, a, b)
        ang = Vec.angle(Vec.sub(b, a), hit[:dir]) * 180.0 / Math::PI
        ang = 180.0 - ang if ang > 90.0
        ang >= 30.0
      end

      def finish(view)
        if @points.size < 2
          reset_state
          return view.invalidate
        end
        end_on_end(view)
        level_to_end_link if BopPick.on?(@settings)
        segs = @points.each_cons(2).map { |a, b| [a, b] }.reject { |a, b| Vec.dist(a, b) < 1.0 }
        if segs.empty?
          reset_state
          return view.invalidate
        end
        if @start_link && %i[reduce node_reduce].include?(@start_link[:kind])
          report(finish_with_reducer(segs, stub: @start_link[:kind] == :node_reduce))
          reset_state
          update_status
          return view.invalidate
        end
        warnings = []
        append = @start_link && %i[append node].include?(@start_link[:kind])
        target = append ? @start_link : nil
        # ending on another run's elbow/tee: join that run so its fitting
        # becomes a tee / cross (same pipe only; different sizes start there)
        if @end_link && @end_link[:kind] == :node
          if append
            warnings << 'ปลายท่อชนข้อต่อของอีกแนวท่อ – ไม่ได้รวมเป็นสามทาง (ให้เริ่มวาดจากข้อต่อนั้นแทน)'
          elsif same_spec?(Builder.run_settings(@end_link[:run]))
            target = @end_link
          else
            warnings << 'ขนาด/วัสดุต่างกัน – เริ่มวาดจากข้อต่อนั้นเพื่อใส่สามทาง + Reducer'
          end
        end
        inv = target ? target[:tr].inverse : H.edit_transform(@model).inverse
        tees = []
        if @start_link && @start_link[:kind] == :tee
          if valid_branch?(@start_link[:hit], segs.first[0], segs.first[1])
            tees << tee_record(@start_link[:hit], @points.first, inv)
          else
            warnings << 'มุมแยกท่อน้อยกว่า 30° – ไม่ใส่ Tee (branch angle < 30°, no tee added)'
          end
        end
        if @end_link && @end_link[:kind] == :tee
          if valid_branch?(@end_link[:hit], segs.last[1], segs.last[0])
            tees << tee_record(@end_link[:hit], @points.last, inv)
          else
            warnings << 'มุมเชื่อมท่อน้อยกว่า 30° – ไม่ใส่ Tee (branch angle < 30°, no tee added)'
          end
        end
        local = segs.map { |a, b| [H.transform_mm(inv, a), H.transform_mm(inv, b)] }

        if target
          warnings += Builder.extend_run(@model, target[:run], local, tees: tees)
          changed = target[:run]
        else
          changed, w = Builder.create_run(@model, local, @settings, tees: tees)
          warnings += w
        end
        adapt_supports(changed)
        warnings << @warn_end if @warn_end
        warnings << flat_drain_warning(segs) if flat_drain_warning(segs)
        report(warnings)
        reset_state
        update_status
        view.invalidate
      rescue StandardError => e
        UI.messagebox("Plant Piping: ไม่สามารถสร้างท่อได้ (could not build run)\n#{e.message}")
        reset_state
        view.invalidate
      end

      # BOP: a line drawn on the beam that ends on the side / a fitting of a
      # pipe of another size – that pipe's centre is the level: the line
      # moves to it as a whole, instead of stepping on its last segment.
      def level_to_end_link
        return if @start_link || !@end_link || !%i[tee node].include?(@end_link[:kind]) || @points.size < 2

        run = @end_link[:kind] == :tee ? @end_link[:hit][:run] : @end_link[:run]
        want = run_lift(run) - bop_lift
        dz = @points[-1][2] - @points[-2][2]
        return if want.abs < 0.05 || (dz - want).abs > 1.0

        @points[0..-2] = @points[0..-2].map { |p| [p[0], p[1], p[2] + dz] }
      end

      # Ending on another run's open end: a line drawn from free space is
      # the same as drawing it out of that end (continue the run, or a
      # reducer + new run). Two linked ends are only met exactly.
      def end_on_end(_view)
        return unless @end_link && @end_link[:kind] == :end

        link = @end_link
        @end_link = nil
        if @start_link
          @warn_end = "ปลายท่อชนปลายท่อ #{link[:run].name} – ต่อตรงจุด Center แต่ไม่ได้รวมแนวท่อ " \
                      '(เริ่มวาดจากปลายท่อนั้นเพื่อให้ต่อเป็นแนวเดียว)'
          return
        end
        @points.reverse!
        kind = same_spec?(Builder.run_settings(link[:run])) ? :append : :reduce
        @start_link = { kind: kind, run: link[:run], tr: link[:tr], point: link[:point] }
        load_settings if kind == :append
      end

      # A drain drawn on snapped points follows them exactly; say so when
      # that leaves it flatter than the code minimum.
      def flat_drain_warning(segs)
        return nil unless Services.gravity?(@settings['service'])

        min = Services.min_drain_slope_pct(@spec.od)
        flat = segs.map do |a, b|
          h = Math.hypot(b[0] - a[0], b[1] - a[1])
          h < 1.0 || (b[2] - a[2]).abs > h ? nil : (a[2] - b[2]) / h * 100.0
        end.compact
        worst = flat.min
        return nil unless worst && worst < min - 1e-6

        "ท่อระบายวาดตามจุดที่สแนป (เส้นไกด์) – ความลาด #{worst.round(2)}% น้อยกว่าขั้นต่ำ #{min}% " \
          '(ปรับระดับเส้นไกด์ หรือวาดโดยไม่สแนปเพื่อให้ใส่ความลาดอัตโนมัติ)'
      end

      # Supports next to the new pipe take it in (shared supports).
      def adapt_supports(run)
        SupportBuilder.adapt(@model, [run]) if run
        SupportBuilder.notify_changed(@model, [run]) if run
      rescue StandardError => e
        puts "Plant Piping: supports not adapted – #{e.message}"
      end

      def report(warnings)
        return if warnings.empty?

        shown = warnings.uniq.first(10)
        more = warnings.uniq.size > 10 ? "\n… (+#{warnings.uniq.size - 10})" : ''
        UI.messagebox("Plant Piping – ข้อควรตรวจสอบ (review):\n\n• #{shown.join("\n• ")}#{more}")
      end

      # ---------- dragging pipe points (1.22.0) ----------
      #
      # Press on a pipe end / corner / branch point and drag: it moves like
      # with the Stretch tool (an end along its pipe, a corner anywhere or
      # along the arrow pressed, a branch along its main pipe), released =
      # done. A click without dragging still starts a line there.

      def dragger
        @picker ||= StretchTool.new.attach(@model)
      end

      # Arrows here: on corners (X / Y / Z) and branch points (along the
      # main) – an open end is dragged along its pipe without one, so a
      # click beside it still starts a line.
      def gizmo_axes(h)
        h[:kind] == :end ? [] : dragger.gizmo_axes(h)
      end

      # A pipe point that can be dragged near +pt+ (world mm), or nil.
      def drag_point(pt)
        dragger.pick_point(pt)
      rescue StandardError
        nil
      end

      def drag_started?(flags, x, y)
        @press && @press[:hit] && (flags & LBUTTON) != 0 &&
          Math.hypot(x - @press[:x], y - @press[:y]) >= DRAG_PX * Hud.scale
      end

      def begin_drag(flags, x, y, view)
        hit = @press[:hit]
        axis = @press[:axis]
        reset_state # the line started by the press is dropped
        d = StretchTool.new.attach(@model)
        if d.drag(hit, axis)
          @dragger = d
          d.onMouseMove(flags, x, y, view)
        else
          UI.beep
        end
        view.invalidate
      end

      # Delete: the end fitting on a pipe end, else the point (a corner
      # becomes one straight, an end loses its last pipe); Shift+Delete: the
      # whole line under the cursor.
      def delete_here(view)
        return UI.beep unless @points.empty?

        target = @gizmo
        target ||= { kind: :pipe, run: @hover[:hit][:run] } if @hover && @hover[:kind] == :tee
        return UI.beep unless target

        warnings, msg =
          if @shift_down
            [RunEditor.delete_run(@model, target[:run]), 'ลบทั้งเส้นแล้ว']
          elsif target[:kind] == :end && (part = end_part_at(target[:run], target[:local]))
            @model.start_operation('Plant Piping: Remove End Part', true)
            part.erase!
            @model.commit_operation
            [[], 'ถอดของที่ปลายท่อออกแล้ว']
          elsif %i[end node].include?(target[:kind])
            ok, w = RunEditor.remove_point(@model, target[:run], target[:local])
            [w, ok ? 'ลบจุดแล้ว' : 'ลบจุดไม่ได้']
          else
            return UI.beep
          end
        Commands.show_warnings(warnings, msg)
        reset_state
        view.invalidate
      rescue StandardError => e
        UI.messagebox("Plant Piping: ลบไม่สำเร็จ\n#{e.message}")
      end

      def end_part_at(run, at)
        run.entities.find do |e|
          H.instance?(e) && (s = e.get_attribute(H::DICT, 'end_part')) && Vec.dist(JSON.parse(s)['at'], at) <= 1.0
        end
      end

      # Right-click on a pipe point / pipe: the same as the keys.
      def getMenu(menu, _flags = nil, _x = nil, _y = nil, view = nil)
        view ||= @model.active_view
        target = @points.empty? && @gizmo
        if target && %i[end node].include?(target[:kind])
          menu.add_item('ลบจุดนี้ (Delete)') { @shift_down = false; delete_here(view) }
        end
        run = target ? target[:run] : (@hover && @hover[:kind] == :tee && @hover[:hit][:run])
        menu.add_item('ลบทั้งเส้น (Shift+Delete)') { @shift_down = true; delete_here(view); @shift_down = false } if run && @points.empty?
        menu.add_item('เมนูท่อ (Tab)') { toggle_menu(view); view.invalidate }
        true
      end
      public :getMenu

      # ---------- on-screen menu (1.22.0) ----------

      # Bar + the ▾ handle at the point being drawn from + the menu if open.
      def hud_buttons(view)
        s = Hud.scale
        list = QuickMenu.bar(@settings, scale: s)
        if (h = handle_button(view, s))
          list << h
        end
        return list unless @menu

        list + QuickMenu.grid(@settings, anchor: @menu, view: view_size(view), scale: s,
                                         presets: @presets || [], endings: menu_endings, ended: !end_part_here.nil?)
      rescue StandardError => e
        puts "Plant Piping menu: #{e.message}"
        []
      end

      def view_size(view)
        [view.respond_to?(:vpwidth) ? view.vpwidth : 1200, view.respond_to?(:vpheight) ? view.vpheight : 800]
      end

      def screen_of(view, mm)
        sc = view.screen_coords(H.to_pt(mm))
        [sc.x.to_f, sc.y.to_f]
      end

      # Small ▾ beside the point the line goes on from: opens the menu there.
      def handle_button(view, s)
        return nil if @points.empty?

        x, y = screen_of(view, @points.last)
        size = (22 * s).round
        QuickMenu::Button.new(id: [:handle], label: '▾', x: x - (34 * s).round, y: y - (34 * s).round, w: size, h: size,
                              on: !@menu.nil?, kind: :button,
                              tip: @points.size == 1 && open_end_start? ? 'เมนู: เปลี่ยนท่อ / ฝาครอบ ก๊อก ที่ปลายท่อนี้ (Tab)' :
                                     'เมนู: เปลี่ยนชนิด/ขนาดท่อตรงจุดนี้ (Tab)')
      end

      def toggle_menu(view, at = nil)
        if @menu
          @menu = nil
          return
        end
        @presets = H.load_presets
        @menu = if at then at
                elsif @points.empty? then [(8 * Hud.scale).round, (24 * Hud.scale).round]
                else screen_of(view, @points.last)
                end
      end

      def hud_click(b, view)
        case b.id[0]
        when :menu then toggle_menu(view, [b.x, b.y + b.h - (18 * Hud.scale).round])
        when :handle then toggle_menu(view, screen_of(view, @points.last))
        when :done then @menu = nil
        when :snap45 then set_pref('snap45', !@settings['snap45'])
        when :bop then set_pref('elevation_ref', @settings['elevation_ref'] == 'bop' ? 'cl' : 'bop')
        when :draft then set_pref('draft', !@settings['draft'])
        when :settings then SettingsDialog.show
        when :library then RefBrowser.show
        when :bom then Commands.bom
        when :type then change_spec(QuickMenu.apply_type(@settings, b.id[1], b.id[2]), view)
        when :size then change_spec(QuickMenu.apply_size(@settings, b.id[1]), view)
        when :preset
          q = (@presets || [])[b.id[1]]
          change_spec(Settings.use_preset(@settings, q), view) if q
        when :ending then put_end(b.id[1], view)
        when :unend then remove_end(view)
        end
        update_status
      rescue StandardError => e
        UI.messagebox("Plant Piping: #{e.message}")
      end

      # A drawing preference (45°, underside, draft): saved for next time,
      # used by this line right away – the pipe being continued stays its own.
      def set_pref(key, value)
        saved = H.save_settings(H.load_settings.merge(key => value))
        @settings[key] = saved[key]
        SettingsDialog.refresh if defined?(SettingsDialog)
      end

      # Another pipe kind / size / tag picked in the menu:
      # * before the first click – simply the pipe drawn next;
      # * on the first point – the line starts there as that pipe (from a
      #   pipe end of another size: a reducer);
      # * part-way – the line so far is built, and goes on from its last
      #   point as the new pipe (a reducer there), as drawn in one go.
      def change_spec(new, view)
        anchor = @menu
        case @points.size
        when 0
          H.save_settings(new)
          load_settings
        when 1
          raw = @start_raw || @points.first
          H.save_settings(new)
          @points = []
          @start_link = nil
          load_settings
          start_run(raw)
          set_anchor
        else
          last = @points.last
          H.save_settings(new)
          finish(view) # the line so far, as it was drawn
          start_run(last)
          set_anchor
        end
        @menu = anchor
        SettingsDialog.refresh if defined?(SettingsDialog)
        view.invalidate
      end

      # The line starts on an open end of a pipe (continue / reducer).
      def open_end_start?
        @start_link && %i[append reduce].include?(@start_link[:kind])
      end

      # What may go on that end (QuickMenu.endings), only before the line
      # has a second point.
      def menu_endings
        return [] unless @points.size == 1 && open_end_start?

        QuickMenu.endings(Builder.run_spec(@start_link[:run]))
      end

      def end_local
        H.transform_mm(@start_link[:tr].inverse, @start_link[:point])
      end

      def end_part_here
        return nil unless @points.size == 1 && open_end_start?

        at = end_local
        @start_link[:run].entities.find do |e|
          H.instance?(e) && (s = e.get_attribute(H::DICT, 'end_part')) && Vec.dist(JSON.parse(s)['at'], at) <= 1.0
        end
      rescue StandardError
        nil
      end

      # Cap / faucet / blind flange on the end the line started from (the
      # line is dropped – nothing was drawn yet).
      def put_end(key, view)
        run = @start_link[:run]
        Builder.add_end_part(@model, run, key, end_local, 0.0)
        name = key == Builder::PARAM_CAP ? 'ฝาครอบ' : Refs.display_name(Refs.get(key)).split(' – ').first
        reset_state
        Sketchup.status_text = "ใส่#{name}ที่ปลาย #{run.name} แล้ว"
        view.invalidate
      end

      def remove_end(view)
        e = end_part_here or return
        @model.start_operation('Plant Piping: Remove End Part', true)
        e.erase!
        @model.commit_operation
        reset_state
        view.invalidate
      end

      # ---------- UI feedback ----------

      def update_vcb
        Sketchup.vcb_label = 'Length'
        return unless @cursor && !@points.empty?

        len = Vec.dist(@cursor, @points.last)
        Sketchup.vcb_value = Sketchup.format_length(H.mm(len))
      end

      def update_status
        svc = Services.get(@settings['service'])
        mode = if @start_link && @start_link[:kind] == :append
                 "ต่อท่อ #{@start_link[:run].name} | "
               else
                 ''
               end
        slope = gravity? ? " | ลาด #{@settings['slope_pct']}% (min #{Services.min_drain_slope_pct(@spec.od)}%)" : ''
        Sketchup.status_text = "#{mode}#{svc[:code]} #{@spec.size} #{@spec.material} #{@spec.rating}#{slope} | " \
                               'คลิกจุด, พิมพ์ความยาว, ลูกศร=ล็อกแกน, Tab/▾=เมนูท่อ (ชนิด ขนาด ฝาครอบ), ' \
                               'ดับเบิลคลิก/Enter=จบ, Esc=ยกเลิก'
      end

      # Before the first click in BOP mode: is the pipe's underside going
      # onto this point, or (not on a beam / floor) is it the centre?
      def bop_note
        return '' unless BopPick.on?(@settings)
        return " · ท้องท่อวางที่จุดนี้ (CL +#{bop_lift.round})" if @bop
        return '' if @rest || @hover

        ' · ท้องท่อ: ชี้ผิว/ขอบ/มุมคาน หรือพื้น (ตอนนี้ = ศูนย์กลาง)'
      end

      def draw_readout(view)
        return unless @cursor

        if @points.empty?
          sc = view.screen_coords(H.to_pt(@cursor))
          tag = @settings['tag'].to_s.empty? ? '' : " · แท็ก #{@settings['tag']}"
          tag += ' · เส้น (ดราฟ)' if @settings['draft']
          tag += bop_note
          txt = "#{@spec.size} #{@settings['service']} · #{@spec.material} #{@spec.rating}#{tag} – คลิกจุดเริ่ม · Tab = เมนูท่อ"
          view.draw_text(Geom::Point3d.new(sc.x + 18, sc.y + 18, 0), txt)
          return
        end

        last = @points.last
        len = Vec.dist(@cursor, last)
        dz = @cursor[2] - last[2]
        txt = "#{@spec.size} #{@settings['service']}  L=#{len.round} mm"
        txt += "  Δz=#{dz.round} mm" if dz.abs >= 1.0
        if @bop
          txt += @bop_base ? "  ระดับตามท่อหลัก (CL +#{bop_lift.round})" : "  ท้องท่อวางที่จุดนี้ (CL +#{bop_lift.round})"
        end
        sc = view.screen_coords(H.to_pt(@cursor))
        view.draw_text(Geom::Point3d.new(sc.x + 18, sc.y + 18, 0), txt)
      end
    end
  end
end
