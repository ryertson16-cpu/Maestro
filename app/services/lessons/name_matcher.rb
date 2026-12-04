module Lessons
  module NameMatcher
    module_function

    def normalize(value)
      value.to_s
           .unicode_normalize(:nfd)
           .gsub(/\p{M}/, "")
           .downcase
           .gsub(/[^a-z0-9]+/, " ")
           .squeeze(" ")
           .strip
    end

    NAME_PARTICLES = %w[de da do das dos e a o as os].freeze

    def similar?(left, right)
      a = normalize(left)
      b = normalize(right)
      return false if a.blank? || b.blank?
      return true if a == b
      return true if a.include?(b) || b.include?(a)

      tokens_a = a.split
      tokens_b = b.split
      return true if tokens_a.first == tokens_b.first && tokens_a.first.to_s.length >= 4

      (tokens_a & tokens_b).size >= 1 && [tokens_a, tokens_b].min_by(&:size).size == 1
    end

    def match_student(name, students)
      students = Array(students)
      ranked = students.filter_map do |student|
        score = student_name_score(name, student.name)
        next if score <= 0

        [student, score]
      end

      if ranked.empty?
        hits = first_name_hits(name, students)
        ranked = hits.map { |student| [student, 40] } if hits.one?
      end
      return if ranked.empty?

      best = ranked.map(&:last).max
      winners = ranked.select { |(_student, score)| score == best }
      winners.one? ? winners.first.first : nil
    end

    def first_name_hits(name, students)
      query = significant_name_tokens(name)
      return [] unless query.one?

      first = query.first
      return [] if first.length < 3

      Array(students).select do |student|
        tokens = significant_name_tokens(student.name)
        tokens.first.present? && name_token_match?(first, tokens.first)
      end
    end

    def student_name_score(left, right)
      a = significant_name_tokens(left)
      b = significant_name_tokens(right)
      return 0 if a.empty? || b.empty?
      return 100 if a == b
      return 95 if a.sort == b.sort
      return 0 unless first_tokens_agree?(a, b)

      shorter, longer = a.size <= b.size ? [a, b] : [b, a]
      if shorter.size >= 2 && tokens_covered?(shorter, longer)
        return 50 + (shorter.size * 10) - ((longer.size - shorter.size) * 2)
      end

      run = leading_token_run(a, b)
      return 0 if run < 2

      30 + (run * 10)
    end

    def significant_name_tokens(value)
      normalize(value).split.reject { |token| NAME_PARTICLES.include?(token) }
    end

    def leading_token_run(left, right)
      return 0 unless first_tokens_agree?(left, right)

      run = 1
      while left[run] && right[run] && token_close?(left[run], right[run])
        run += 1
      end
      run
    end

    def first_tokens_agree?(left, right)
      return false if left.empty? || right.empty?
      return true if token_close?(left.first, right.first)
      return false unless later_agreements(left.drop(1), right.drop(1)) >= 2

      spelling_slip?(left.first, right.first, limit: 2)
    end

    def later_agreements(left, right)
      unused = right.dup
      left.count do |token|
        index = unused.index { |candidate| token_close?(token, candidate) }
        next false unless index

        unused.delete_at(index)
        true
      end
    end

    def tokens_covered?(needles, haystack)
      unused = haystack.dup
      needles.all? do |needle|
        index = unused.index { |candidate| token_close?(needle, candidate) }
        next false unless index

        unused.delete_at(index)
        true
      end
    end

    def token_close?(left, right, limit: 1)
      return true if name_token_match?(left, right)

      spelling_slip?(left, right, limit: limit)
    end

    def spelling_slip?(left, right, limit:)
      return false if left.length < 4 || right.length < 4
      return false unless left[0] == right[0]

      edit_distance(left, right) <= limit
    end

    def edit_distance(left, right)
      previous = (0..right.length).to_a
      left.each_char.with_index do |left_char, left_index|
        current = [left_index + 1]
        right.each_char.with_index do |right_char, right_index|
          cost = left_char == right_char ? 0 : 1
          current << [
            current[right_index] + 1,
            previous[right_index + 1] + 1,
            previous[right_index] + cost
          ].min
        end
        previous = current
      end
      previous.last
    end

    def name_token_match?(left, right)
      return true if left == right
      return true if left.length >= 3 && right.length >= 3 && (left.start_with?(right) || right.start_with?(left))
      return true if left.length == 1 && right.start_with?(left)
      return true if right.length == 1 && left.start_with?(right)

      false
    end

    def discipline_match?(left, right)
      return true if similar?(left, right)

      a = core_discipline(left)
      b = core_discipline(right)
      return false if a.blank? || b.blank?
      return true if a == b
      return true if a.length >= 4 && b.length >= 4 && (a.start_with?(b) || b.start_with?(a))

      false
    end

    def professor_in_text?(text, professor_or_names)
      needles = identity_tokens(professor_or_names)
      return false if needles.empty?

      hay_tokens = normalize(text).split
      needles.any? { |needle| hay_tokens.include?(needle) }
    end

    def identity_tokens(professor_or_names)
      names = if professor_or_names.respond_to?(:timetable_search_names)
                professor_or_names.timetable_search_names
              else
                Array(professor_or_names)
              end

      names.flat_map { |name| normalize(name).split }
           .select { |token| token.length >= 4 }
           .uniq
    end

    def classroom_in_text?(text, classroom_name)
      hay = normalize(text)
      needle = normalize(classroom_name)
      return false if hay.blank? || needle.blank?
      return true if hay == needle

      wanted = serie_and_letter(classroom_name)
      mentioned = serie_and_letters(text)
      return mentioned.include?(wanted) if wanted.present? && mentioned.any?
      return true if needle.length >= 4 && hay.include?(needle)
      return false if wanted.blank?

      serie, letter = wanted
      hay.match?(/\b#{Regexp.escape(serie)}\s*(a|o)?\s*(serie)?\s*#{Regexp.escape(letter)}\b/)
    end

    def serie_and_letter(name)
      serie_and_letters(name).first
    end

    def serie_and_letters(name)
      normalize(name).scan(/\b(\d+)\s*(a|o)?\s*(serie)?\s*([a-z])\b/).map do |match|
        [match[0], match[3]]
      end
    end

    def weekday_in_text(text, filename: nil)
      from_file = weekday_from_filename(filename)
      return from_file if from_file

      n = normalize(text)
      days = %w[segunda terca quarta quinta sexta sabado domingo]
      counts = days.map { |day| [day, n.scan(/\b#{day}\b/).size] }
      best = counts.max_by { |(_day, count)| count }
      best && best[1].positive? ? best[0] : nil
    end

    def weekday_from_filename(filename)
      n = normalize(filename)
      %w[segunda terca quarta quinta sexta sabado domingo].find { |day| n.include?(day) }
    end

    def core_discipline(value)
      aliases = {
        "georgrafia" => "geografia",
        "lingua portuguesa" => "portugues",
        "producao textual" => "portugues",
        "educacao f" => "educacao fisica",
        "imunulogia" => "imunologia",
        "recomposicao mat" => "matematica"
      }
      n = normalize(value)
      n = aliases.fetch(n, n)
      n.gsub(/\b(disciplina|componente|curricular|aula de|aula)\b/, "")
       .squeeze(" ")
       .strip
    end
  end
end
