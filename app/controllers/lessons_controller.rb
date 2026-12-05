class LessonsController < ApplicationController
  before_action :authenticate_professor!
  before_action :set_lesson,
                only: %i[show edit update destroy copy]

  def index
    @classrooms = current_professor.classrooms.order(:name)
    base = current_professor.lessons.where(individual: false)
    @unfiltered_count = base.count
    @periods = base.where.not(siage_period: [ nil, "" ]).distinct.order(:siage_period).pluck(:siage_period)

    lessons = base.includes(:classroom, :course, :activity).order(lesson_date: :desc, created_at: :desc)
    lessons = lessons.where(classroom_id: params[:classroom_id]) if params[:classroom_id].present?
    lessons = lessons.where(siage_period: params[:periodo]) if params[:periodo].present?

    records = lessons.to_a
    records = records.select { |lesson| lesson_matches_query?(lesson) } if params[:q].present?
    @siage_shipments = SiageShipment
                       .where(professor: current_professor, lesson_id: records.map(&:id))
                       .newest
                       .group_by(&:lesson_id)
                       .transform_values(&:first)

    records = records.select { |lesson| lesson_matches_status?(lesson) } if params[:status].in?(%w[conferido pendente])
    records = records.select { |lesson| lesson_card_kind(lesson) == params[:tipo] } if params[:tipo].in?(%w[aula avaliacao atividade])
    @lessons = records
    @lesson_count = records.size
  end

  def export
    lessons = exportable_lessons
    payload = Lessons::Packager.new(lessons: lessons).to_pretty_json
    filename = pack_filename(lessons)

    if params[:download].present?
      send_data payload,
                filename: filename,
                type: "application/json; charset=utf-8",
                disposition: "attachment"
    else
      render plain: payload, content_type: "application/json; charset=utf-8"
    end
  end

  def preview
    raw = pack_raw
    classroom = destination_classroom
    if raw.blank?
      redirect_to lessons_path({ classroom_id: classroom&.id }.compact), alert: "Cole o JSON ou escolha o arquivo .maestro.json."
      return
    end

    result = Lessons::Importer.new(professor: current_professor, raw: raw, classroom: classroom).preview
    unless result.ok
      redirect_to lessons_path({ classroom_id: classroom&.id }.compact), alert: result.error
      return
    end

    @preview = result
    @pack = raw
    @destination = classroom
  end

  def import
    raw = pack_raw
    classroom = destination_classroom

    result = Lessons::Importer.new(
      professor: current_professor,
      raw: raw,
      classroom: classroom
    ).call

    parts = []
    parts << "#{result.imported} aula(s) recebida(s)." if result.imported.positive?
    parts << "#{result.skipped} já existiam nesta turma." if result.skipped.positive?
    parts.concat(result.errors)

    path = lessons_path({ classroom_id: classroom&.id }.compact)
    if result.imported.positive?
      redirect_to path, notice: parts.join(" ")
    else
      redirect_to path, alert: parts.join(" ").presence || "Nenhuma aula recebida."
    end
  end

  def new
    @lesson = current_professor.lessons.new(
      lesson_date: lesson_date_from_params,
      classroom_id: params[:classroom_id].presence || remembered_classroom&.id
    )

    @classrooms = current_professor.classrooms.order(:name)
    @courses = current_professor.courses.active.order(:name)
    @plan_templates = current_professor.lesson_plan_templates.order(:title)
    apply_timetable_prefill(@lesson)
    @weekday_entries = weekday_entries_for(@lesson)
    @lesson.build_activity
  end

  def create
    @lesson = current_professor.lessons.new(lesson_params)

    classroom = current_professor.classrooms.find(
      lesson_params[:classroom_id]
    )

    @lesson.classroom = classroom

    if lesson_params[:lesson_plan_template_id].present?
      template = current_professor.lesson_plan_templates.find_by(id: lesson_params[:lesson_plan_template_id])
      template&.apply_to(@lesson)
    end

    if @lesson.has_activity?
      @lesson.build_activity unless @lesson.activity.present?
    else
      @lesson.activity = nil
    end

    if @lesson.save
      redirect_to attendance_records_path(
                    classroom_id: @lesson.classroom_id,
                    attendance_date: @lesson.lesson_date
                  ),
                  flash: {
                    maestro_recap: Maestro::ActionRecap.new(current_professor).lesson_saved(@lesson)
                  }
    else
      load_form_options
      @lesson.build_activity if @lesson.has_activity? &&
                                @lesson.activity.blank?

      render :new, status: :unprocessable_entity
    end
  rescue ActiveRecord::RecordNotFound
    @lesson.errors.add(
      :classroom,
      "não foi encontrada."
    )

    load_form_options
    render :new, status: :unprocessable_entity
  end

  def show
    @classrooms = current_professor.classrooms.order(:name)
  end

  def copy
    classroom = current_professor.classrooms.find(params[:classroom_id])
    lesson_date = Date.parse(params[:lesson_date].to_s)
    replica = Lessons::Copier.new(
      professor: current_professor,
      lesson: @lesson,
      classroom: classroom,
      lesson_date: lesson_date,
      copy_activities: params[:copy_activities].to_s != "0"
    ).call

    redirect_to lesson_path(replica),
                notice: "Aula copiada para #{classroom.name} em #{l(lesson_date)}."
  rescue Date::Error
    redirect_to lesson_path(@lesson), alert: "Informe uma data válida."
  rescue ActiveRecord::RecordNotFound
    redirect_to lesson_path(@lesson), alert: "Turma não encontrada."
  rescue ActiveRecord::RecordInvalid => error
    redirect_to lesson_path(@lesson),
                alert: error.record.errors.full_messages.to_sentence
  end

  def copy_parallels
    copies = @lesson.copy_to_parallels!
    notice = if copies.any?
      "Aula copiada para #{copies.map { |lesson| lesson.classroom.name }.to_sentence}. Cada turma fica com a própria chamada."
    else
      "Nenhuma turma paralela nova para receber esta aula."
    end
    redirect_to lesson_path(@lesson), notice: notice
  end

  def edit
    load_form_options
    @lesson.build_activity if @lesson.has_activity? &&
                              @lesson.activity.blank?
  end

  def update
    if lesson_params[:lesson_plan_template_id].present?
      template = current_professor.lesson_plan_templates.find_by(id: lesson_params[:lesson_plan_template_id])
      template&.apply_to(@lesson)
    end

    if @lesson.update(lesson_params)
      redirect_to attendance_records_path(
                    classroom_id: @lesson.classroom_id,
                    attendance_date: @lesson.lesson_date
                  ),
                  flash: {
                    maestro_recap: Maestro::ActionRecap.new(current_professor).lesson_saved(@lesson, updated: true)
                  }
    else
      load_form_options
      @lesson.build_activity if @lesson.has_activity? &&
                                @lesson.activity.blank?

      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    classroom_id = @lesson.classroom_id
    lesson_date = @lesson.lesson_date
    @lesson.destroy

    redirect_to after_destroy_path(classroom_id, lesson_date),
                notice: "Aula excluída com sucesso."
  end

  def generate_from_timetable
    lesson_date = Date.parse(params[:lesson_date].to_s)
    create_all = ActiveModel::Type::Boolean.new.cast(params[:create_all]) ||
                 params[:classroom_id].blank? ||
                 params[:timetable].present?

    day = Lessons::DayLessonsFromTimetable.new(
      professor: current_professor,
      lesson_date: lesson_date,
      upload: params[:timetable]
    ).call

    unless day[:ok]
      render json: { ok: false, error: day[:error] }, status: :unprocessable_entity
      return
    end

    if create_all
      render json: day.merge(redirect_url: lessons_path)
      return
    end

    classroom = current_professor.classrooms.find(params[:classroom_id])
    result = Lessons::TimetableLessonGenerator.new(
      professor: current_professor,
      classroom: classroom,
      lesson_date: lesson_date,
      upload: nil,
      course: current_professor.courses.find_by(id: params[:course_id])
    ).call

    payload = result[:ok] ? result : { ok: true }
    render json: payload.merge(message: [day[:message], payload[:message]].compact.join(" "))
  rescue ActiveRecord::RecordNotFound
    render json: { ok: false, error: "Turma não encontrada." },
           status: :not_found
  rescue Date::Error
    render json: { ok: false, error: "Data da aula inválida." },
           status: :unprocessable_entity
  end

  private

  helper_method :lesson_card_kind, :lesson_card_kind_label

  def destination_classroom
    return if params[:classroom_id].blank?

    current_professor.classrooms.find_by(id: params[:classroom_id])
  end

  def pack_raw
    raw = params[:pack].to_s
    upload = params[:file]
    raw = upload.read if raw.blank? && upload.respond_to?(:read)
    raw.to_s
  end

  def lesson_matches_query?(lesson)
    query = I18n.transliterate(params[:q].to_s.strip).downcase
    return true if query.blank?
    return true if I18n.transliterate(lesson.theme.to_s).downcase.include?(query)

    date = lesson_query_date(params[:q].to_s.strip)
    date.present? && lesson.lesson_date == date
  end

  def lesson_query_date(query)
    Date.iso8601(query)
  rescue Date::Error
    begin
      Date.strptime(query, "%d/%m/%Y")
    rescue Date::Error
      nil
    end
  end

  def lesson_matches_status?(lesson)
    current = @siage_shipments[lesson.id]&.status.presence || "pending"
    case params[:status]
    when "conferido" then current == "verified"
    when "pendente" then current == "pending"
    else true
    end
  end

  def lesson_card_kind(lesson)
    type = lesson.activity&.activity_type.to_s
    mode = lesson.siage_class_mode.to_s
    if mode.match?(/avalia/i) || type.match?(/prova|simulado/i)
      "avaliacao"
    elsif lesson.has_activity? || lesson.activity.present?
      "atividade"
    else
      "aula"
    end
  end

  def lesson_card_kind_label(lesson)
    { "avaliacao" => "Avaliação", "atividade" => "Atividade" }.fetch(lesson_card_kind(lesson), "Aula")
  end

  def set_lesson
    @lesson = current_professor.lessons
                               .includes(:classroom, :course, :activity)
                               .find(params[:id])
  end

  def exportable_lessons
    scope = current_professor.lessons
                             .where(individual: false)
                             .includes(
                               :classroom,
                               :course,
                               :siage_shipments,
                               classroom: :grade_level,
                               attendance_records: { enrollment: :student },
                               activity: [
                                 { activity_questions: { image_attachment: :blob } },
                                 { activity_submissions: :student },
                                 { exam_assignments: :student },
                                 {
                                   adapted_versions: [
                                     :activity_questions,
                                     :recipient_students,
                                     { activity_submissions: :student }
                                   ]
                                 }
                               ]
                             )
                             .order(:lesson_date, :created_at)

    if params[:id].present?
      [ scope.find(params[:id]) ]
    elsif params[:classroom_id].present?
      scope.where(classroom_id: params[:classroom_id]).to_a
    else
      scope.to_a
    end
  end

  def pack_filename(lessons)
    if lessons.size == 1
      lesson = lessons.first
      stamp = lesson.lesson_date&.iso8601 || "aula"
      slug = lesson.theme.to_s.parameterize.presence || "aula"
      "aula-#{slug}-#{stamp}.maestro.json"
    else
      "aulas-#{Date.current.iso8601}.maestro.json"
    end
  end

  def after_destroy_path(classroom_id, lesson_date)
    if params[:return_to] == "diary"
      attendance_records_path(
        classroom_id: classroom_id,
        attendance_date: lesson_date
      )
    else
      lessons_path(classroom_id: classroom_id)
    end
  end

  def load_form_options
    @classrooms = current_professor.classrooms.order(:name)
    @courses = current_professor.courses.active.order(:name)
    @plan_templates = current_professor.lesson_plan_templates.order(:title)
  end

  def apply_timetable_prefill(lesson)
    return if lesson.classroom_id.blank? || lesson.lesson_date.blank? || params[:period].blank?

    entry = current_professor.timetable_entries.find_by(
      classroom_id: lesson.classroom_id,
      weekday: lesson.lesson_date.cwday,
      period: params[:period].to_i
    )
    return unless entry

    lesson.course_id ||= entry.course_id
    lesson.siage_time_slot = entry.time_slot_label
    lesson.theme ||= "Aula de #{entry.course&.name || 'componente'}"
    template = matching_plan_template(lesson.course_id)
    template&.apply_to(lesson)
  end

  def matching_plan_template(course_id)
    return if course_id.blank?

    current_professor.lesson_plan_templates.where(course_id: course_id).order(updated_at: :desc).first ||
      current_professor.lesson_plan_templates.where(course_id: nil).order(updated_at: :desc).first
  end

  def weekday_entries_for(lesson)
    return TimetableEntry.none if lesson.lesson_date.blank?

    current_professor.timetable_entries
                     .joins(:classroom)
                     .includes(:classroom, :course)
                     .where(weekday: lesson.lesson_date.cwday)
                     .order("timetable_entries.period, classrooms.name")
  end

  def lesson_date_from_params
    return Date.current if params[:lesson_date].blank?

    Date.parse(params[:lesson_date].to_s)
  rescue Date::Error
    Date.current
  end

  def lesson_params
    params.require(:lesson).permit(
      :lesson_date,
      :theme,
      :classroom_id,
      :course_id,
      :content,
      :objective,
      :methodology,
      :skills,
      :siage_period,
      :siage_class_mode,
      :siage_class_type,
      :siage_time_slot,
      :lesson_plan_template_id,
      :has_activity,
      activity_attributes: [
        :id,
        :title,
        :activity_type,
        :maximum_score,
        :due_date,
        :visible_to_students,
        :description,
        :instructions,
        :_destroy
      ]
    )
  end
end