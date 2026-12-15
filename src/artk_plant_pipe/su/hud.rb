# frozen_string_literal: true

module ArtK
  module PlantPipe
    # Axis arrows on a pipe point (1.22.0): drawn a fixed size on screen;
    # an arrow under the cursor picks that axis.
    module Gizmo
      RED = [220, 40, 40].freeze
      GREEN = [20, 160, 60].freeze
      BLUE = [30, 80, 230].freeze
      ORANGE = [255, 140, 0].freeze
      XYZ = [[[1.0, 0.0, 0.0], RED], [[0.0, 1.0, 0.0], GREEN], [[0.0, 0.0, 1.0], BLUE]].freeze
      LEN = 64 # px
      INNER = 14

      module_function

      # [[axis, from_px, to_px], ...] – axes seen end-on are left out. The
      # arrows start outside +inner+ mm (the fitting you click to start a
      # line there stays clickable).
      def arrows(view, origin, axes, inner = 0.0)
        s = Hud.scale
        o = view.screen_coords(ModelHelpers.to_pt(origin))
        axes.filter_map do |axis, _|
          q = view.screen_coords(ModelHelpers.to_pt(Vec.add(origin, Vec.scale(axis, 1000.0))))
          dx = q.x - o.x
          dy = q.y - o.y
          len = Math.hypot(dx, dy)
          next if len < 1e-3

          ux = dx / len
          uy = dy / len
          start = [INNER * s, len * inner.to_f / 1000.0 + 4 * s].max
          stop = start + (LEN - INNER) * s
          [axis, [o.x + ux * start, o.y + uy * start], [o.x + ux * stop, o.y + uy * stop]]
        end
      rescue StandardError
        []
      end

      # The axis whose arrow is under (x, y), or nil.
      def pick(view, origin, axes, x, y, inner: 0.0)
        tol = 7 * Hud.scale
        best = arrows(view, origin, axes, inner).map do |axis, a, b|
          [axis, seg_dist([x, y], a, b)]
        end.select { |_, d| d <= tol }.min_by { |_, d| d }
        best && best[0]
      end

      def seg_dist(p, a, b)
        abx = b[0] - a[0]
        aby = b[1] - a[1]
        l2 = abx * abx + aby * aby
        t = l2.zero? ? 0.0 : (((p[0] - a[0]) * abx + (p[1] - a[1]) * aby) / l2).clamp(0.0, 1.0)
        Math.hypot(p[0] - a[0] - t * abx, p[1] - a[1] - t * aby)
      end

      def draw(view, origin, axes, active: nil, inner: 0.0)
        colors = axes.to_h
        arrows(view, origin, axes, inner).each do |axis, a, b|
          on = active && Vec.length(Vec.cross(axis, active)) < 1e-3
          view.line_stipple = ''
          view.line_width = on ? 4 : 2
          view.drawing_color = Sketchup::Color.new(*colors[axis])
          pa = Geom::Point3d.new(a[0], a[1], 0)
          pb = Geom::Point3d.new(b[0], b[1], 0)
          view.draw2d(GL_LINES, [pa, pb])
          ux = (b[0] - a[0]) / Math.hypot(b[0] - a[0], b[1] - a[1])
          uy = (b[1] - a[1]) / Math.hypot(b[0] - a[0], b[1] - a[1])
          h = 9 * Hud.scale
          [[-uy, ux], [uy, -ux]].each do |nx, ny|
            view.draw2d(GL_LINES, [pb, Geom::Point3d.new(b[0] - ux * h + nx * h * 0.5, b[1] - uy * h + ny * h * 0.5, 0)])
          end
        end
        view.line_width = 1
      rescue StandardError
        nil
      end
    end

    # Draws the on-screen menu laid out by QuickMenu (screen pixels).
    module Hud
      BG = [255, 255, 255].freeze
      LINE = [200, 205, 214].freeze
      BTN = [242, 244, 247].freeze
      HOVER = [224, 234, 255].freeze
      ACCENT = [21, 112, 239].freeze
      FG = [29, 35, 48].freeze
      MUTED = [102, 112, 133].freeze
      WHITE = [255, 255, 255].freeze

      module_function

      # HiDPI: SketchUp's view pixels are physical pixels.
      def scale
        UI.respond_to?(:scale_factor) ? UI.scale_factor.to_f.clamp(1.0, 4.0) : 1.0
      rescue StandardError
        1.0
      end

      def color(rgb)
        Sketchup::Color.new(*rgb)
      end

      def draw(view, buttons, hover: nil)
        return if buttons.nil? || buttons.empty?

        s = scale
        view.line_stipple = ''
        view.line_width = 1
        buttons.each do |b|
          case b.kind
          when :panel
            rect(view, b, BG, LINE)
          when :label
            text(view, [b.x, b.y + b.h / 2.0], b.label, MUTED, 8 * s, center: false)
          else
            over = hover && hover.id == b.id
            bg = b.on ? ACCENT : (over ? HOVER : BTN)
            rect(view, b, bg, b.on || over ? ACCENT : LINE)
            text(view, b.center, b.label, b.on ? WHITE : FG, 9 * s, center: true)
          end
        end
      end

      def rect(view, b, fill, line)
        pts = [[b.x, b.y], [b.x + b.w, b.y], [b.x + b.w, b.y + b.h], [b.x, b.y + b.h]]
                .map { |x, y| Geom::Point3d.new(x, y, 0) }
        view.drawing_color = color(fill)
        view.draw2d(GL_QUADS, pts)
        view.drawing_color = color(line)
        view.draw2d(GL_LINE_LOOP, pts)
      end

      # Text centred on +at+ (or starting at it), vertically centred.
      def text(view, at, str, rgb, size, center:)
        opts = { color: color(rgb), size: size.round }
        opts[:align] = TextAlignCenter if center && defined?(TextAlignCenter)
        if defined?(TextVerticalAlignCenter)
          opts[:vertical_align] = TextVerticalAlignCenter
          y = at[1]
        else
          y = at[1] - size * 0.8
        end
        x = center && !defined?(TextAlignCenter) ? at[0] - str.to_s.length * size * 0.3 : at[0]
        view.draw_text(Geom::Point3d.new(x, y, 0), str.to_s, opts)
      rescue ArgumentError, TypeError
        view.draw_text(Geom::Point3d.new(at[0], at[1] - size * 0.8, 0), str.to_s)
      end
    end
  end
end
