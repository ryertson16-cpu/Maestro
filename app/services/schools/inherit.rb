module Schools
  class Inherit
    Result = Data.define(:days, :slots, :classrooms)

    def self.key(name)
      I18n.transliterate(name.to_s).downcase.gsub(/[^a-z0-9]+/, " ").squeeze(" ").strip
    end

    def initialize(professor:, school:)
      @professor = professor
      @school = school
    end

    def call
      source = source_school
      return Result.new(0, 0, 0) if source.blank?

      copy_crest(source)
      days = copy_days(source)
      slots = copy_timetable(source)
      Result.new(days, slots, @classrooms_created.to_i)
    end

    private

    def source_school
      key = self.class.key(@school.name)
      return if key.blank?

      School.where.not(professor_id: @professor.id).includes(:professor).select do |school|
        self.class.key(school.name) == key
      end.max_by do |school|
        [ school.professor.school_calendar_days.count, school.professor.timetable_entries.count ]
      end
    end

    def copy_crest(source)
      return unless source.crest.attached?
      return if @school.crest.attached?

      @school.crest.attach(source.crest.blob)
    end

    def copy_days(source)
      created = 0
      source.professor.school_calendar_days.find_each do |day|
        record = @professor.school_calendar_days.find_or_initialize_by(day: day.day)
        next if record.persisted?

        record.kind = day.kind
        record.name = day.name
        record.save!
        created += 1
      end
      created
    end

    def copy_timetable(source)
      created = 0
      @classrooms_created = 0
      source.professor.classrooms.includes(:grade_level, :course, timetable_entries: :course).find_each do |sala|
        next if sala.timetable_entries.empty?

        destino = classroom_for(sala)
        sala.timetable_entries.each do |slot|
          next if destino.timetable_entries.exists?(weekday: slot.weekday, period: slot.period)

          destino.timetable_entries.create!(
            professor: @professor,
            weekday: slot.weekday,
            period: slot.period,
            time_slot: slot.time_slot,
            course: course_for(slot.course)
          )
          created += 1
        end
      end
      created
    end

    def classroom_for(sala)
      found = @professor.classrooms.find_by(name: sala.name, school_year: sala.school_year)
      return found if found

      @classrooms_created += 1
      @professor.classrooms.create!(
        name: sala.name,
        school_year: sala.school_year,
        grade_level: grade_level_for(sala.grade_level),
        course: course_for(sala.course),
        shift: sala.shift,
        active: true
      )
    end

    def grade_level_for(serie)
      return if serie.blank?

      @professor.grade_levels.find_or_create_by!(name: serie.name) { |item| item.active = true }
    end

    def course_for(course)
      return if course.blank?

      @professor.courses.find_or_create_by!(name: course.name) do |item|
        item.knowledge_area = course.knowledge_area
        item.active = true
      end
    end
  end
end
