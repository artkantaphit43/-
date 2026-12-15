# frozen_string_literal: true

module ArtK
  module PlantPipe
    # Pipe cutting plan (ตารางตัดท่อ): which pieces are cut from which stock
    # length, what is left over, and how many lengths to buy.
    #
    # Input: the BOM pipe records (one per pipe piece; 'length_mm' is the real
    # cut length incl. the ends that go into sockets / threads, 'stick_m' the
    # stock length of that pipe kind). Pieces of the same pipe (material,
    # size, rating) are packed together whatever service they carry – it is
    # the same pipe on the rack.
    #
    # Packing: best-fit decreasing – the longest piece first, into the stock
    # length it leaves the least over in (else a new length). Every cut costs
    # the saw kerf; a piece that takes the rest of a length needs no cut.
    # A piece longer than a stock length is made of whole lengths joined in
    # line plus the remainder, which is packed like any other piece.
    module CutPlan
      KERF_MM = 3.0        # saw cut, per cut
      MIN_REUSE_MM = 300.0 # an offcut this long is kept for later (ใช้ได้)

      Stick = Struct.new(:stock, :cuts, :rest, :whole, keyword_init: true) do
        def used
          cuts.sum
        end

        def reusable?(min = MIN_REUSE_MM)
          rest >= min
        end
      end

      Group = Struct.new(:material, :size, :rating, :stock, :sticks, :pieces, :length_mm, :joins,
                         keyword_init: true) do
        def count
          sticks.size
        end

        # Share of the bought pipe that ends up in the model (%).
        def efficiency
          bought = sticks.size * stock
          bought.positive? ? (length_mm / bought * 100.0) : 0.0
        end

        def reusable(min = MIN_REUSE_MM)
          sticks.select { |s| s.reusable?(min) }.sum(&:rest)
        end

        def scrap(min = MIN_REUSE_MM)
          sticks.reject { |s| s.reusable?(min) }.sum(&:rest)
        end
      end

      module_function

      # records: BOM records (hashes); returns [Group] sorted like the BOM.
      def plan(records, kerf: KERF_MM)
        groups = {}
        records.each do |r|
          next unless r['type'].to_s == 'pipe'

          len = r['length_mm'].to_f
          stock = r['stick_m'].to_f * 1000.0
          next unless len >= 1.0 && stock >= 1.0

          key = [(r['catalog_name'] || r['material']).to_s, r['size'].to_s, r['rating'].to_s, stock]
          (groups[key] ||= []) << len
        end
        groups.map { |(mat, size, rating, stock), lens| pack(mat, size, rating, stock, lens, kerf) }
              .sort_by { |g| [g.material, Bom.size_sort_key(g.size), g.rating] }
      end

      def pack(mat, size, rating, stock, lens, kerf)
        sticks = []
        joins = 0
        parts = []
        lens.each do |len|
          whole = (len / stock).floor
          rest = len - whole * stock
          rest = 0.0 if rest < 1.0
          if rest.zero? && whole.positive?
            whole -= 1
            rest = stock
          end
          whole.times { sticks << Stick.new(stock: stock, cuts: [stock], rest: 0.0, whole: true) }
          joins += whole
          parts << rest
        end
        parts.sort.reverse_each do |len|
          best = sticks.reject(&:whole).select { |s| s.rest + 1e-6 >= len }.min_by(&:rest)
          best ||= Stick.new(stock: stock, cuts: [], rest: stock, whole: false).tap { |s| sticks << s }
          best.cuts << len
          left = best.rest - len
          # the cut itself takes the kerf (nothing to cut when the piece is
          # what is left of the length)
          best.rest = left < kerf ? 0.0 : left - kerf
          best.whole = true if best.cuts.size == 1 && (len - stock).abs < 1e-6
        end
        sticks.each { |s| s.rest = s.rest.round(1) }
        Group.new(material: mat, size: size, rating: rating, stock: stock,
                  sticks: sticks.sort_by { |s| [s.whole ? 0 : 1, s.rest] },
                  pieces: lens.size, length_mm: lens.sum, joins: joins)
      end

      # Purchase lines for the pipe: [material, size, rating, stock m, count].
      def purchase(groups)
        groups.map { |g| [g.material, g.size, g.rating, (g.stock / 1000.0).round(2), g.count] }
      end

      def csv_rows(groups)
        rows = [['Pipe', 'Size', 'Rating', 'Stock (m)', 'Length no.', 'Cuts (m)', 'Offcut (m)', 'Offcut']]
        groups.each do |g|
          g.sticks.each_with_index do |s, i|
            rows << [g.material, g.size, g.rating, (g.stock / 1000.0).round(2), i + 1,
                     s.cuts.map { |c| (c / 1000.0).round(3) }.join(' + '), (s.rest / 1000.0).round(3),
                     s.rest.zero? ? '-' : (s.reusable? ? 'reusable' : 'scrap')]
          end
        end
        rows
      end
    end
  end
end
