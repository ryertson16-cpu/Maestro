class CouncilNotesController < ApplicationController
  before_action :authenticate_professor!
  before_action :set_context, except: :update

  def index
    @notes = CouncilNote
             .where(professor: current_professor, classroom: @classroom, bimester: @bimester)
             .includes(:student)
             .index_by(&:student_id)
    @students = Enrollment
                .where(professor: current_professor, classroom: @classroom, status: "active")
                .includes(:student)
                .joins(:student)
                .order("students.name")
                .map(&:student)
  end

  def generate
    students = Enrollment
               .where(professor: current_professor, classroom: @classroom, status: "active")
               .includes(:student)

    students.each do |enrollment|
      built = Council::NoteBuilder.new(
        professor: current_professor,
        classroom: @classroom,
        student: enrollment.student,
        bimester: @bimester
      ).call

      note = CouncilNote.find_or_initialize_by(
        professor: current_professor,
        classroom: @classroom,
        student: enrollment.student,
        bimester: @bimester
      )
      note.body = built.body
      note.trend = built.trend
      note.previous_snapshot = built.snapshot
      note.generated_at = Time.current
      note.save!
    end

    redirect_to council_notes_path(classroom_id: @classroom.id, bimester: @bimester),
                notice: "Pareceres gerados. Revise antes do conselho."
  end

  def update_all
    saved = 0
    notes_param.each do |id, attrs|
      note = current_professor.council_notes.find_by(id: id)
      next if note.blank?
      next unless note.classroom_id == @classroom.id && note.bimester == @bimester

      body = attrs[:body].to_s
      next if body.blank?

      note.update!(body: body)
      saved += 1
    end

    redirect_to council_notes_path(classroom_id: @classroom.id, bimester: @bimester),
                notice: "Pareceres da turma salvos (#{saved})."
  end

  def update
    note = current_professor.council_notes.find(params[:id])
    if note.update(body: params[:body])
      redirect_to council_notes_path(classroom_id: note.classroom_id, bimester: note.bimester),
                  notice: "Parecer atualizado."
    else
      redirect_to council_notes_path(classroom_id: note.classroom_id, bimester: note.bimester),
                  alert: note.errors.full_messages.to_sentence
    end
  end

  private

  def notes_param
    raw = params[:notes]
    return {} if raw.blank?

    raw.to_unsafe_h.transform_values { |attrs| ActionController::Parameters.new(attrs).permit(:body) }
  end

  def set_context
    @classrooms = current_professor.classrooms.order(:name)
    @classroom = resolve_classroom(fallback: true)
    @bimester = (1..4).cover?(params[:bimester].to_i) ? params[:bimester].to_i : Siage.bimester_for_date(Date.current)

    redirect_to classrooms_path, alert: "Cadastre uma turma para o conselho de classe." if @classroom.blank?
  end
end
