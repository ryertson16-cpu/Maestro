module GradeLevels
  class Tree
    LABELS = {
      integral_tecnico: "Integral Técnico",
      integral: "Integral",
      regular: "Regular"
    }.freeze
    ORDER = %i[integral_tecnico integral regular].freeze

    def self.call(professor)
      new(professor).call
    end

    def initialize(professor)
      @professor = professor
      @rooms = professor.classrooms.includes(:grade_level, :school_course).to_a
      @levels = professor.grade_levels.to_a
    end

    def call
      assigned = {}
      pending = []

      @rooms.each do |room|
        key = explicit_modality(room)
        if key
          assigned[room] = key
        else
          pending << room
        end
      end

      pending.reject! do |room|
        key = modality_from_course(room, assigned)
        next false unless key

        assigned[room] = key
        true
      end

      pending.reject! do |room|
        next false unless room.shift == "full_time"

        assigned[room] = :integral
        true
      end

      grouped = Hash.new { |hash, key| hash[key] = [] }
      assigned.each { |room, key| grouped[key] << room }

      if grouped.keys.one?
        grouped[grouped.keys.first].concat(pending)
      elsif pending.any?
        grouped[:regular].concat(pending)
      end

      ORDER.filter_map { |key| branch_for(key, grouped[key]) }
    end

    private

    def branch_for(key, rooms)
      return if rooms.blank?

      {
        key: key,
        label: LABELS.fetch(key),
        count: rooms.size,
        grade_level: level_named(LABELS.fetch(key)),
        years: years_for(rooms)
      }
    end

    def years_for(rooms)
      rooms.group_by { |room| year_label(room) }
           .reject { |label, _rooms| label.blank? }
           .sort_by { |label, _rooms| label[/\d+/].to_i }
           .map do |label, year_rooms|
             {
               label: label,
               count: year_rooms.size,
               grade_level: level_named(label)
             }
           end
    end

    def level_named(label)
      wanted = Lessons::NameMatcher.normalize(label)
      @levels.find { |level| Lessons::NameMatcher.normalize(level.name) == wanted }
    end

    def explicit_modality(room)
      level = Lessons::NameMatcher.normalize(room.grade_level&.name)
      return :integral_tecnico if level.match?(/\bintegral\b/) && level.match?(/\btecnico\b/)
      return :integral if level.match?(/\bintegral\b/)
      return :regular if level.match?(/\bregular\b/)

      text = Lessons::NameMatcher.normalize("#{level} #{room.school_course&.name} #{room.name}")
      tecnico = text.match?(/\btecnico\b/)
      integral = text.match?(/\bintegral\b/) || (room.shift == "full_time" && tecnico)
      return :integral_tecnico if integral && tecnico
      return :integral if integral
      return :regular if tecnico

      nil
    end

    def modality_from_course(room, assigned)
      return if room.school_course_id.blank?

      keys = assigned.filter_map { |other, key|
        key if other.school_course_id == room.school_course_id
      }.uniq
      keys.first if keys.one?
    end

    def year_label(room)
      number = year_number(room.name)
      level_name = room.grade_level&.name.to_s
      number ||= year_number(level_name) unless modality_name?(level_name)
      "#{number}º ano" if number
    end

    def modality_name?(name)
      normalized = Lessons::NameMatcher.normalize(name)
      normalized.match?(/\b(integral|regular)\b/) && !normalized.match?(/\b(ano|serie)\b/)
    end

    def year_number(text)
      normalized = Lessons::NameMatcher.normalize(text)
      match = normalized.match(/\b(\d+)\s*(ano|serie)\b/)
      return match[1].to_i if match

      pair = Lessons::NameMatcher.serie_and_letter(text)
      pair[0].to_i if pair
    end
  end
end
