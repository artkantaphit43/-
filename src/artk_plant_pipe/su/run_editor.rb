# frozen_string_literal: true

require 'json'

module ArtK
  module PlantPipe
    # Keeps a run's stored centreline and the pipe you see in step.
    #
    # Every piece of a run is regenerated from its centreline, so a pipe
    # stretched with SketchUp's own tools (Push/Pull inside the pipe, Scale,
    # Move of the end vertices) used to be ignored: fittings snapped to the
    # old end and a Rebuild shrank the pipe back. Now:
    #   * apply      – moves centreline points and carries valves, supports
    #                  and end fittings along (RunEdit), then rebuilds;
    #   * inspect    – reads every pipe back from its mesh: an open end that
    #                  was stretched along the pipe becomes a centreline move;
    #                  anything else (bent, moved sideways, resized by Scale,
    #                  pushed into a fitting) is reported – it returns to the
    #                  recorded shape on the next rebuild;
    #   * AutoSync   – runs inspect right after you stretch a pipe (or leave
    #                  the pipe you edited), as part of the same undo step.
    module RunEditor
      H = ModelHelpers
      TOL = RunEdit::TOL

      module_function

      # ---- editing ----

      def valve_instances(run)
        Collector.pieces(run, 'valve')
      end

      def end_part_instances(run)
        run.entities.select { |e| H.instance?(e) && e.get_attribute(H::DICT, 'end_part') }
      end

      def data(run)
        {
          'cl' => H.get_json(run, 'cl', []), 'tees' => H.get_json(run, 'tees', []),
          'joins' => H.get_json(run, 'joins', []), 'supports' => H.get_json(run, 'supports', []),
          'valves' => valve_instances(run).map do |v|
            { 'at' => JSON.parse(v.get_attribute(H::DICT, 'at')), 'dir' => JSON.parse(v.get_attribute(H::DICT, 'dir')) }
          end,
          'end_parts' => end_part_instances(run).map { |e| JSON.parse(e.get_attribute(H::DICT, 'end_part')) }
        }
      end

      # Move centreline points of +run+ (run-local mm) and rebuild.
      # Returns [ok, warnings].
      def apply(model, run, moves, name: 'Plant Piping: Stretch Pipe', transparent: false)
        before = data(run)
        after, warnings = RunEdit.move_points(before, moves)
        return [false, warnings] unless after

        model.start_operation(name, true, false, transparent)
        store(run, after)
        warnings += Builder.render(model, run, Builder.run_settings(run))
        warnings += branch_warnings(model, run)
        model.commit_operation
        SupportBuilder.notify_changed(model, [run]) # other extensions' supports follow the pipe
        [true, warnings.uniq]
      rescue StandardError
        model.abort_operation
        raise
      end

      # The whole run up / down by +dz+ (run-local mm) with its valves,
      # supports and end fittings – a pipe on the rack keeping its underside
      # when its size or insulation changes (BOP, 1.21.2). Not when it is
      # joined to another run. Stores the data only; the caller renders.
      # True when moved.
      def lift!(model, run, dz)
        before = data(run)
        return false if Migrate.tied?(model, run, before)

        moves = before['cl'].flatten(1).uniq { |p| p.map { |c| c.round(3) } }.map { |p| [p, Vec.add(p, [0.0, 0.0, dz])] }
        after, = RunEdit.move_points(before, moves)
        return false unless after

        # what a hanger hangs from stays where it is
        after['supports'].zip(before['supports']).each { |a, b| a['target'] = b['target'] if b.key?('target') }
        store(run, after)
        true
      end

      # ---- branch slid along its main pipe (1.22.0) ----
      #
      # The branch that leaves a main pipe at +tee_at+ (run-local) moves by
      # +d+ (world mm, along the main) with everything on it – valves,
      # hangers, end fittings – and every run branching off it in turn.
      # The tee stays on the same straight of the main pipe, clear of its
      # fittings and of the other branches. Returns [ok, warnings].
      def slide_branch(model, run, tee_at, d)
        all = Collector.all_runs(model)
        tr_of = all.to_h
        tee = H.get_json(run, 'tees', []).find { |t| Vec.dist(t['at'], tee_at) <= TOL }
        return [false, ['ไม่พบจุดแยกท่อ (branch tee not found)']] unless tee

        main, main_tr = all.find { |r, _| r.persistent_id == tee['main_pid'] }
        return [false, ['ไม่พบท่อหลักของจุดแยกนี้ (main pipe not found)']] unless main

        tree = branch_tree(all, run, main)
        return [false, ['แนวท่อนี้ (หรือท่อที่แยกจากมัน) ต่อกับท่ออื่นอีกจุด – เลื่อนทั้งชุดไม่ได้ ' \
                        '(connected elsewhere too)']] unless tree

        world_at = H.transform_mm(tr_of[run], tee_at)
        new_main = H.transform_mm(main_tr.inverse, Vec.add(world_at, d))
        err = slide_check(model, all, main, new_main, tree)
        return [false, [err]] if err

        model.start_operation('Plant Piping: เลื่อนท่อแยก', true)
        warnings = []
        tree.each do |r|
          inv = tr_of[r].inverse
          dl = Vec.sub(H.transform_mm(inv, d), H.transform_mm(inv, [0.0, 0.0, 0.0]))
          shift_run!(r, dl)
          warnings.concat(Builder.render(model, r, Builder.run_settings(r)).map { |w| "#{r.name}: #{w}" })
        end
        model.commit_operation
        SupportBuilder.notify_changed(model, tree)
        [true, warnings.uniq]
      rescue StandardError
        model.abort_operation
        raise
      end

      # +run+ and the runs branching off it (and off those), as long as none
      # of them is tied to anything else than that tree and +run+'s main.
      def branch_tree(all, run, main)
        tree = [run]
        loop do
          pids = tree.map(&:persistent_id)
          more = all.map(&:first).reject { |r| tree.include?(r) || r == main }.select do |r|
            (H.get_json(r, 'tees', []) + H.get_json(r, 'joins', [])).any? { |t| pids.include?(t['main_pid']) }
          end
          break if more.empty?

          tree.concat(more)
        end
        pids = tree.map(&:persistent_id)
        ok = tree.all? do |r|
          (H.get_json(r, 'tees', []) + H.get_json(r, 'joins', [])).all? do |t|
            pids.include?(t['main_pid']) || (r == run && t['main_pid'] == main.persistent_id)
          end
        end
        own = H.get_json(run, 'tees', []).count { |t| t['main_pid'] == main.persistent_id } +
              H.get_json(run, 'joins', []).count { |t| t['main_pid'] == main.persistent_id }
        ok && own == 1 ? tree : nil
      end

      # Why the tee cannot sit at +at+ (main-local) on +main+, or nil.
      def slide_check(model, all, main, at, tree)
        cl = H.get_json(main, 'cl', [])
        i = RunEdit.segment_index(cl, at)
        return 'จุดแยกต้องอยู่บนท่อหลักช่วงเดิม (the tee must stay on the main pipe)' unless i

        spec = Builder.run_spec(main)
        rs = Builder.run_settings(main)
        c = Builder.tee_c_for(spec, rs)
        ends = Collector.open_ends(cl)
        cl[i].each do |p|
          room = c + (ends.any? { |q| Vec.dist(q, p) <= TOL } ? 0.0 : Builder.elbow_take_for(spec, rs, 90.0)) + 10.0
          next if Vec.dist(p, at) >= room

          return "ชิดข้อต่อ/ปลายท่อหลักเกินไป (ต้องห่าง ≥ #{room.round} มม.)"
        end
        main_tr = all.to_h[main]
        all.each do |r, tr|
          next if tree.include?(r)

          H.get_json(r, 'tees', []).each do |t|
            next unless t['main_pid'] == main.persistent_id

            q = H.transform_mm(main_tr.inverse, H.transform_mm(tr, t['at']))
            next if Vec.dist(q, at) >= 2 * c + 10.0

            return "ชิดท่อแยก #{r.name} เกินไป (ต้องห่าง ≥ #{(2 * c + 10).round} มม.)"
          end
        end
        nil
      end

      # Every point of +run+'s data moved by +dl+ (run-local mm).
      def shift_run!(run, dl)
        before = data(run)
        out = RunEdit.deep_copy(before)
        out['cl'] = before['cl'].map { |a, b| [Vec.add(a, dl), Vec.add(b, dl)] }
        %w[valves supports end_parts].each { |k| out[k].each { |rec| RunEdit.shift(rec, dl) } }
        store(run, out)
        %w[tees joins].each do |k|
          H.set_json(run, k, before[k].map { |t| t.merge('at' => Vec.add(t['at'], dl)) })
        end
        smooth = H.get_json(run, 'smooth', [])
        H.set_json(run, 'smooth', smooth.map { |p| Vec.add(p, dl) }) unless smooth.empty?
      end

      # ---- deleting a point (1.22.0) ----
      #
      # A corner taken out: the two pipes either side become one straight
      # from neighbour to neighbour (things on them are put onto it). An
      # open end taken out: its last pipe goes, the line ends at the point
      # before. Points joined to another run stay. Returns [ok, warnings].
      def remove_point(model, run, at)
        d = data(run)
        if RunEdit.locked_points(d).any? { |p| Vec.dist(p, at) <= TOL }
          return [false, ['จุดนี้ต่อกับแนวท่ออื่นอยู่ ลบไม่ได้ (connected to another run)']]
        end

        cl = d['cl']
        idx = cl.each_index.select { |i| cl[i].any? { |p| Vec.dist(p, at) <= TOL } }
        out = RunEdit.deep_copy(d)
        case idx.size
        when 1 # an open end: its pipe goes
          return [false, ['ท่อนี้มีช่วงเดียว – ลบทั้งเส้นด้วย Shift+Delete']] if cl.size == 1

          gone = cl[idx.first]
          keep = gone.find { |p| Vec.dist(p, at) > TOL }
          out['cl'] = cl.reject.with_index { |_, i| i == idx.first }
          remap = ->(p) { RunEdit.segment_index([gone], p) && !RunEdit.segment_index(out['cl'], p) ? :drop : p }
          moved_end = keep
        when 2 # a corner: one straight from neighbour to neighbour
          sa = cl[idx[0]]
          sb = cl[idx[1]]
          a = sa.find { |p| Vec.dist(p, at) > TOL }
          b = sb.find { |p| Vec.dist(p, at) > TOL }
          return [false, ['ท่อสองข้างย้อนทับกัน ลบมุมนี้ไม่ได้']] if Vec.dist(a, b) < TOL

          out['cl'] = cl.each_with_index.filter_map do |seg, i|
            next if i == idx[1]

            i == idx[0] ? [a, b] : seg
          end
          u = Vec.unit(Vec.sub(b, a))
          len = Vec.dist(a, b)
          remap = lambda do |p|
            if RunEdit.segment_index([sa], p) then Vec.add(a, Vec.scale(u, [Vec.dist(a, p), len].min))
            elsif RunEdit.segment_index([sb], p) then Vec.sub(b, Vec.scale(u, [Vec.dist(b, p), len].min))
            else p
            end
          end
          moved_end = nil
        else
          return [false, ['จุดแยกสามทาง/สี่ทางในแนวเดียวกัน ลบไม่ได้ (junction)']]
        end
        smooth = H.get_json(run, 'smooth', []).reject { |p| Vec.dist(p, at) <= TOL }

        model.start_operation('Plant Piping: ลบจุด', true)
        warnings = []
        valves = valve_instances(run)
        keep_v = []
        out['valves'].each_with_index do |rec, i|
          to = remap.call(rec['at'])
          if to == :drop
            valves[i].erase!
            warnings << 'วาล์วบนท่อที่ลบถูกลบด้วย (valve on the removed pipe deleted)'
            next
          end
          if rec['dir'] && !Vec.dist(to, rec['at']).zero?
            seg = out['cl'][RunEdit.segment_index(out['cl'], to) || 0]
            w = Vec.unit(Vec.sub(seg[1], seg[0]))
            rec['dir'] = Vec.dot(rec['dir'], w) >= 0 ? w : Vec.scale(w, -1.0)
          end
          rec['at'] = to
          keep_v << rec
        end
        out['valves'] = keep_v
        out['supports'] = out['supports'].filter_map do |rec|
          to = remap.call(rec['at'])
          if to == :drop
            warnings << 'ซัพพอร์ตบนท่อที่ลบถูกลบด้วย (support removed)'
            next
          end

          RunEdit.shift(rec, Vec.sub(to, rec['at']))
          rec
        end
        # a cap / faucet on the end taken out goes to the new end
        moved_end = nil unless moved_end && Collector.open_ends(out['cl']).any? { |q| Vec.dist(q, moved_end) <= TOL }
        out['end_parts'].each { |rec| rec['at'] = moved_end.dup if moved_end && Vec.dist(rec['at'], at) <= TOL }
        store(run, out)
        H.set_json(run, 'smooth', smooth)
        warnings += Builder.render(model, run, Builder.run_settings(run))
        warnings += branch_warnings(model, run)
        model.commit_operation
        SupportBuilder.notify_changed(model, [run])
        [true, warnings.uniq]
      rescue StandardError
        model.abort_operation
        raise
      end

      # The whole run deleted (Shift+Delete in the Draw Pipe tool); runs
      # that branched off it are told. Returns warnings.
      def delete_run(model, run)
        name = run.name
        pid = run.persistent_id
        model.start_operation('Plant Piping: ลบทั้งเส้น', true)
        run.erase!
        model.commit_operation
        orphans = Collector.all_runs(model).map(&:first).select do |r|
          (H.get_json(r, 'tees', []) + H.get_json(r, 'joins', [])).any? { |t| t['main_pid'] == pid }
        end
        orphans.map { |r| "#{r.name}: ท่อหลัก #{name} ถูกลบ – ข้อต่อที่จุดแยกยังอยู่ (main pipe deleted)" }
      rescue StandardError
        model.abort_operation
        raise
      end

      # Writes edited data (RunEdit's) back onto +run+ and its pieces.
      def store(run, after)
        H.set_json(run, 'cl', after['cl'])
        H.set_json(run, 'supports', after['supports'])
        valve_instances(run).zip(after['valves']).each do |v, rec|
          v.set_attribute(H::DICT, 'at', JSON.generate(rec['at']))
          v.set_attribute(H::DICT, 'dir', JSON.generate(rec['dir']))
        end
        end_part_instances(run).zip(after['end_parts']).each do |e, rec|
          e.set_attribute(H::DICT, 'end_part', JSON.generate(rec))
        end
      end

      # Runs branching off +run+ whose connection point is no longer on it.
      def branch_warnings(model, run)
        runs = Collector.all_runs(model)
        mine = runs.find { |r, _| r == run } or return []
        cl = H.get_json(run, 'cl', [])
        inv = mine[1].inverse
        out = []
        runs.each do |other, tr|
          next if other == run

          (H.get_json(other, 'tees', []) + H.get_json(other, 'joins', [])).each do |t|
            next unless t['main_pid'] == run.persistent_id

            at = H.transform_mm(inv, H.transform_mm(tr, Builder.join_main_point(t)))
            on = cl.flatten(1).any? { |p| Vec.dist(p, at) <= TOL } || RunEdit.segment_index(cl, at)
            out << "#{other.name}: จุดต่อแยกไม่อยู่บนท่อนี้แล้ว ตรวจจุดต่อ (branch point is off this pipe now)" unless on
          end
        end
        out
      end

      # ---- reading pipes back from their geometry ----

      def open_ends(run)
        cl = H.get_json(run, 'cl', [])
        links = H.get_json(run, 'tees', []) + H.get_json(run, 'joins', [])
        Collector.open_ends(cl).reject { |p| links.any? { |t| Vec.dist(p, t['at']) <= TOL } }
      end

      # Mesh vertices of a pipe group (run-local mm, its transformation
      # applied). Nested groups (the end-centre circle) are left out.
      def pipe_points(pipe)
        tr = pipe.transformation
        pts = []
        pipe.definition.entities.grep(Sketchup::Edge).each do |e|
          pts << e.start.position << e.end.position
        end
        pts.uniq.map { |p| H.from_pt(p.transform(tr)) }
      end

      # { moves: [[from, to], ...], issues: [text, ...] } for one run.
      def inspect(run)
        ends = open_ends(run)
        moves = []
        issues = []
        Collector.pieces(run, 'pipe').each do |pipe|
          g = H.get_json(pipe, 'geom') or next
          next if g['path'] # bent along a curve: edited through its centre line only

          a = g['a']
          b = g['b']
          len = Vec.dist(a, b)
          next if len < TOL

          open_a = ends.any? { |p| Vec.dist(p, a) <= TOL }
          open_b = ends.any? { |p| Vec.dist(p, b) <= TOL }
          ea, eb, known = extensions(pipe, g, len, open_a, open_b)
          at, bt = placed_ends(pipe, a, b, ea, eb)
          m = RunEdit.measure_pipe(at, bt, ea, eb, pipe.get_attribute(H::DICT, 'od').to_f / 2.0, pipe_points(pipe))
          next unless m

          u = Vec.unit(Vec.sub(b, a))
          name = "#{run.name} ท่อ #{pipe.get_attribute(H::DICT, 'length_mm').to_f.round} mm"
          issues << "#{name}: ขนาดถูกเปลี่ยนด้วย Scale (resized by Scale) – เปลี่ยนขนาดที่ Settings แล้ว Rebuild" if m[:radial]
          unless known
            # older pipe between two fittings: only its total length is known
            issues << "#{name}: #{issue_text(false, false)}" if (m[:da] + m[:db]).abs > TOL || m[:lateral] > TOL
            next
          end
          [[a, m[:a], open_a], [b, m[:b], open_b]].each do |old, now, open|
            next if Vec.dist(old, now) <= TOL

            off_axis = Vec.length(Vec.cross(Vec.sub(now, a), u)) > TOL
            if open && !off_axis
              moves << [old, now]
            else
              issues << "#{name}: #{issue_text(open, off_axis)}"
            end
          end
        end
        { moves: moves.uniq, issues: issues.uniq }
      end

      # Where the recorded centre-line ends a / b are now (run-local mm). A
      # group pipe was built in run coordinates, so its transformation is
      # the edit; a component pipe is built along its own Z axis
      # (base_len long, from the cut end at a − ea), so its ends are mapped
      # from there.
      def placed_ends(pipe, a, b, ea, eb)
        tr = pipe.transformation
        base = pipe.get_attribute(H::DICT, 'base_len').to_f
        return [H.transform_mm(tr, a), H.transform_mm(tr, b)] unless base.positive?

        cut = Vec.dist(a, b) + ea + eb
        [H.transform_mm(tr, [0.0, 0.0, base * ea / cut]), H.transform_mm(tr, [0.0, 0.0, base * (cut - eb) / cut])]
      end

      # How far the mesh runs past each end into its fittings: recorded since
      # 1.6.2; for older pipes open ends have none and a single joined end
      # takes the rest of the cut length. known = false when both ends are
      # joined on an older pipe (only the sum is known then).
      def extensions(pipe, g, len, open_a, open_b)
        return [g['ea'].to_f, g['eb'].to_f, true] if g.key?('ea')

        ext = [pipe.get_attribute(H::DICT, 'length_mm').to_f - len, 0.0].max
        if open_a && open_b then [0.0, 0.0, true]
        elsif open_a then [0.0, ext, true]
        elsif open_b then [ext, 0.0, true]
        else [ext / 2.0, ext / 2.0, false]
        end
      end

      def issue_text(open, off_axis)
        if off_axis
          'ถูกเลื่อน/หมุนออกจากแนว (moved off its line) – ใช้เครื่องมือ "ยืด/ย้ายท่อ" แทน'
        elsif !open
          'ปลายที่ต่อกับข้อต่อถูกยืด (stretched into a fitting) – ใช้เครื่องมือ "ยืด/ย้ายท่อ" แทน'
        end
      end

      # Bring stretched open ends into the centreline. Returns
      # { synced: [run, ...], issues: [...], warnings: [...] }.
      def sync(model, runs, transparent: false)
        out = { synced: [], issues: [], warnings: [] }
        runs.each do |run|
          next unless run.valid?

          if Builder.deletions?(run) # pieces deleted to re-route: let them go now
            model.start_operation('Plant Piping: Remove Deleted Pipes', true, false, transparent)
            w = Builder.render(model, run, Builder.run_settings(run))
            model.commit_operation
            out[:warnings].concat(w.map { |x| "#{run.name}: #{x}" })
            out[:synced] << run
          end
          r = inspect(run)
          out[:issues].concat(r[:issues])
          next if r[:moves].empty?

          ok, w = apply(model, run, r[:moves], name: 'Plant Piping: Follow Stretched Pipe', transparent: transparent)
          out[:warnings].concat(w.map { |x| "#{run.name}: #{x}" })
          out[:synced] << run if ok
        end
        out
      end

      # Safety net when a tool starts: runs in the active context whose
      # pipes were stretched (and not yet read back) are brought in step, so
      # the tool snaps to the ends you see.
      def sync_context(model)
        return unless defined?(AutoSync) && AutoSync.enabled?

        runs = H.context_runs(model).map(&:first)
        res = sync(model, runs)
        return if res[:synced].empty?

        Sketchup.status_text = "Plant Piping: อัปเดตความยาวท่อตามที่ยืดแล้ว (#{res[:synced].map(&:name).join(', ')})"
      rescue StandardError => e
        puts "Plant Piping sync: #{e.message}"
      end
    end

    # Reads stretched pipes back automatically after each edit.
    module AutoSync
      H = ModelHelpers
      PREF = 'ArtK_PlantPipe'

      class << self
        def enabled?
          Sketchup.read_default(PREF, 'auto_sync', true) ? true : false
        end

        def enabled=(on)
          Sketchup.write_default(PREF, 'auto_sync', on ? true : false)
        end

        def attach(model)
          return unless model && Sketchup.const_defined?(:ModelObserver)

          @observers ||= {}
          return if @observers[model.object_id]

          obs = ModelObs.new
          model.add_observer(obs)
          @observers[model.object_id] = obs
        end

        def later(model)
          return if @busy || @pending || !enabled?

          @pending = true
          UI.start_timer(0, false) do
            @pending = false
            check(model)
          end
        end

        # Runs owning a pipe group that is open for editing right now – wait
        # until the user leaves it (rebuilding would erase the open group).
        def editing(model)
          path = model.active_path || []
          runs = path.each_cons(2).map do |owner, child|
            owner if H.run?(owner) && H.type_of(child) == 'pipe'
          end.compact
          # inside a run (deleting pieces): checked once you leave it
          runs << path.last if path.last && H.run?(path.last)
          runs
        end

        # A straight pipe is one shared component per size: opened for
        # editing (Push/Pull inside), it would change every pipe of that
        # size – make the opened one its own first, then reopen it.
        def unique_open_pipe(model)
          path = model.active_path or return
          pipe = path.last
          return unless pipe.is_a?(Sketchup::ComponentInstance) && H.type_of(pipe) == 'pipe'
          return unless pipe.definition.count_instances > 1

          model.start_operation('Plant Piping: Make Pipe Unique', true, false, true)
          model.close_active if model.respond_to?(:close_active)
          pipe.make_unique
          model.active_path = path if model.respond_to?(:active_path=)
          model.commit_operation
          Sketchup.status_text = 'Plant Piping: แยกท่อท่อนนี้ออกมาแก้ (make unique) – ท่ออื่นขนาดเดียวกันไม่เปลี่ยน'
        rescue StandardError => e
          model.abort_operation
          puts "Plant Piping make unique: #{e.message}"
        end

        def check(model)
          return if @busy || (model.respond_to?(:valid?) && !model.valid?)

          unique_open_pipe(model)
          open_now = editing(model)
          candidates = ((@watch || []) + H.selected_runs(model)).select(&:valid?).uniq - open_now
          @watch = open_now
          return if candidates.empty?

          @busy = true
          res = RunEditor.sync(model, candidates, transparent: true)
          unless res[:synced].empty?
            Sketchup.status_text = "Plant Piping: อัปเดตความยาวท่อตามที่ยืดแล้ว (#{res[:synced].map(&:name).join(', ')})"
          end
          if res[:synced].empty? && !res[:issues].empty?
            Sketchup.status_text = "Plant Piping: #{res[:issues].first} (ตรวจท่อ เพื่อดูทั้งหมด)"
          end
        rescue StandardError => e
          puts "Plant Piping auto sync: #{e.message}"
        ensure
          @busy = false
        end
      end

      if Sketchup.const_defined?(:ModelObserver)
        class ModelObs < Sketchup::ModelObserver
          def onTransactionCommit(model)
            AutoSync.later(model)
          end

          def onActivePathChanged(model)
            AutoSync.later(model)
          end
        end
      end

      if Sketchup.const_defined?(:AppObserver)
        class AppObs < Sketchup::AppObserver
          def onNewModel(model)
            AutoSync.attach(model)
          end

          def onOpenModel(model)
            AutoSync.attach(model)
          end
        end
      end
    end
  end
end
