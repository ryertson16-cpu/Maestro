class GradesController < ApplicationController
  before_action :authenticate_professor!
  before_action :set_classroom

  def index
    @visao_anual = params[:bimester].to_s == "ano"
    load_classroom_students

    if @visao_anual
      @rows = build_annual_rows
      @statistics = build_annual_statistics
      return
    end

    @bimester = selected_bimester
    @settings = load_bimester_settings
    @setting = @settings[@bimester]
    @activities = load_activities
    @recovery_grades_by_student = load_recovery_grades
    load_official_grades
    @grading_policy = GradingPolicy.for(@classroom.course)
    @rows = build_student_rows
    @statistics = build_statistics
  end

  def save_grading_policy
    course = @classroom.course
    unless course
      redirect_to grades_path(classroom_id: @classroom.id, bimester: params[:bimester]),
                  alert: "Defina a disciplina da turma para guardar a regra da prévia."
      return
    end

    policy = GradingPolicy.for(course)
    policy.weights = {
      "1" => params[:weight_1],
      "2" => params[:weight_2],
      "3" => params[:weight_3]
    }
    policy.rec_rule = GradingPolicy::RULES.key?(params[:rec_rule].to_s) ? params[:rec_rule] : "substitui"
    policy.late_counts = params[:late_counts].to_s == "1"
    policy.save!
    redirect_to grades_path(classroom_id: @classroom.id, bimester: params[:bimester]),
                notice: "Regra da prévia SIAGE salva para #{course.name}."
  rescue ActiveRecord::RecordInvalid => error
    redirect_to grades_path(classroom_id: @classroom.id, bimester: params[:bimester]),
                alert: error.record.errors.full_messages.to_sentence
  end

  def save_bimester_settings
    setting = @classroom.bimester_settings.find_or_initialize_by(
      bimester: params[:bimester].to_i
    )

    setting.minimum_score = params[:minimum_score]

    if setting.save
      redirect_to grades_path(
        classroom_id: @classroom.id,
        bimester: setting.bimester
      ), notice: "Configuração do bimestre salva com sucesso."
    else
      redirect_to grades_path(
        classroom_id: @classroom.id,
        bimester: setting.bimester
      ), alert: setting.errors.full_messages.to_sentence
    end
  end

  def close_bimester
    setting = @classroom.bimester_settings.find_or_initialize_by(
      bimester: params[:bimester].to_i
    )

    setting.minimum_score =
      params[:minimum_score].presence || 6.0

    setting.save!

    if setting.closed?
      setting.reopen!
      message = "Bimestre reaberto para edição."
    else
      setting.close!
      message = "Bimestre fechado com sucesso."
    end

    redirect_to grades_path(
      classroom_id: @classroom.id,
      bimester: setting.bimester
    ), notice: message
  rescue ActiveRecord::RecordInvalid => error
    redirect_to grades_path(
      classroom_id: @classroom.id,
      bimester: params[:bimester]
    ), alert: error.record.errors.full_messages.to_sentence
  end

  def save_recovery
    student = @classroom.students.find(params[:student_id])
    bimester = params[:bimester].to_i

    recovery = RecoveryGrade.find_or_initialize_by(
      student: student,
      classroom: @classroom,
      bimester: bimester
    )

    recovery.professor = current_professor
    recovery.score = params[:score]
    recovery.notes = params[:notes]

    recovery.save!

    redirect_to grades_path(
      classroom_id: @classroom.id,
      bimester: bimester
    ), flash: {
      maestro_recap: Maestro::ActionRecap.new(current_professor).recovery(
        classroom: @classroom,
        bimester: bimester,
        student_name: student.name.to_s.split.first
      )
    }
  rescue ActiveRecord::RecordNotFound
    redirect_to grades_path(
      classroom_id: @classroom.id,
      bimester: params[:bimester]
    ), alert: "Aluno não encontrado."
  rescue ActiveRecord::RecordInvalid => error
    redirect_to grades_path(
      classroom_id: @classroom.id,
      bimester: params[:bimester]
    ), alert: error.record.errors.full_messages.to_sentence
  end

  def report
    @bimester = selected_bimester

    @setting = @classroom.bimester_settings.find_by(
      bimester: @bimester
    )

    load_classroom_students
    @activities = load_activities
    @recovery_grades_by_student = load_recovery_grades
    load_official_grades
    @rows = build_student_rows

    pdf = build_grades_pdf

    send_data pdf.render,
              filename: "boletim-#{@classroom.name.parameterize}-bimestre-#{@bimester}.pdf",
              type: "application/pdf",
              disposition: "attachment"
  end

  private

  def set_classroom
    @classroom = resolve_classroom(fallback: true)

    if @classroom.blank?
      redirect_to classrooms_path, alert: "Cadastre uma turma para lançar as médias."
      return
    end
  rescue ActiveRecord::RecordNotFound
    redirect_to classrooms_path, alert: "Turma não encontrada."
  end

  def selected_bimester
    value = params[:bimester].to_i

    (1..4).cover?(value) ? value : 1
  end

  def load_bimester_settings
    @classroom.bimester_settings.index_by(&:bimester).tap do |settings|
      (1..4).each do |number|
        settings[number] ||= @classroom.bimester_settings.build(
          bimester: number,
          minimum_score: 6.0
        )
      end
    end
  end

  def load_activities
    Grades::BimesterScore.activities_for(@classroom, @bimester)
  end

  def load_official_grades
    @oficiais = Grades::MediaBimestral.da_turma(@classroom, @bimester)
    @imported_at = @oficiais.values.filter_map(&:imported_at).max
  end

  def load_classroom_students
    @enrollments = @classroom.enrollments.includes(:student).joins(:student).order("students.name")
    @students = @enrollments.map(&:student)
    @enrollment_by_student_id = @enrollments.index_by(&:student_id)
  end

  def build_student_rows
    @students.map do |student|
      recovery = @recovery_grades_by_student[student.id]
      score = Grades::BimesterScore.new(
        student: student,
        activities: @activities,
        recovery: recovery
      )
      oficial = @oficiais[student.id]
      exibida = Grades::MediaBimestral.exibida(oficial: oficial, caderno: score.final_score)

      grades = @activities.filter_map do |activity|
        next unless activity.assigned_to?(student)
        next if activity.regular? && activity.replacing_version_for(student).present?

        submission = activity.activity_submissions.find do |item|
          item.student_id == student.id
        end

        {
          activity: activity,
          submission: submission,
          score: submission&.score
        }
      end

      {
        student: student,
        enrollment: @enrollment_by_student_id&.[](student.id),
        grades: grades,
        average: score.average,
        recovery: recovery,
        final_score: score.final_score,
        oficial: oficial,
        exibida: exibida,
        diverge: Grades::MediaBimestral.diverge?(oficial: oficial, caderno: score.final_score),
        previa: student.siage_preview(@bimester, classroom: @classroom),
        situation: situation_for(
          exibida,
          @setting&.minimum_score || 6.0
        )
      }
    end
  end

  def situation_for(score, minimum_score)
    return :without_grades unless NumericScore.recorded?(score)
    return :approved if score >= minimum_score.to_d

    :recovery
  end

  def build_annual_rows
    oficiais = OfficialGrade.where(classroom_id: @classroom.id, bimester: 1..4).to_a
    @anual_tem_siage = oficiais.any?
    atividades = (1..4).index_with { |numero| Grades::BimesterScore.activities_for(@classroom, numero) }
    recuperacoes = RecoveryGrade.where(classroom: @classroom, bimester: 1..4)
                                 .index_by { |item| [ item.student_id, item.bimester ] }

    @students.map do |student|
      medias = (1..4).map do |numero|
        lista = oficiais.select { |nota| nota.student_id == student.id && nota.bimester == numero }
        oficial = Grades::MediaBimestral.escolher(lista, @classroom)
        caderno = Grades::BimesterScore.new(
          student: student,
          activities: atividades[numero],
          recovery: recuperacoes[[ student.id, numero ]]
        ).final_score
        Grades::MediaBimestral.exibida(oficial: oficial, caderno: caderno)
      end
      anual = Grades::ResultadoAnual.call(medias)
      situacao = case anual[:resultado]
                 when :aprovado then :aprovado
                 when :recuperacao, :reprovado then :recuperacao
                 else :em_andamento
                 end

      {
        student: student,
        enrollment: @enrollment_by_student_id[student.id],
        medias: medias,
        media_anual: situacao == :em_andamento ? nil : anual[:media],
        situacao: situacao
      }
    end
  end

  def build_annual_statistics
    medias = @rows.filter_map { |row| row[:media_anual] }

    {
      students: @students.count,
      fechados: medias.size,
      average: medias.any? ? (medias.sum(&:to_d) / medias.size).round(2) : nil,
      approved: @rows.count { |row| row[:situacao] == :aprovado },
      recovery: @rows.count { |row| row[:situacao] == :recuperacao },
      origem: @anual_tem_siage ? :siage : :caderno,
      siage_students: nil
    }
  end

  def build_statistics
    base = {
      students: @students.count,
      activities: @activities.count,
      origem: @oficiais.present? ? :siage : :caderno,
      siage_students: @oficiais.present? ? @oficiais.size : nil
    }
    if @oficiais.present?
      medias = @rows.filter_map do |row|
        nota = row[:oficial]&.period_average
        nota if NumericScore.recorded?(nota)
      end
      minimo = (@setting&.minimum_score || 6.0).to_d
      base.merge(
        average: medias.any? ? (medias.sum(&:to_d) / medias.size).round(2) : nil,
        approved: medias.count { |nota| nota.to_d >= minimo },
        recovery: medias.count { |nota| nota.to_d < minimo },
        without_grades: @students.count - medias.size
      )
    else
      scores = @rows.filter_map { |row| row[:final_score] }
      base.merge(
        average: scores.any? ? (scores.sum / scores.size).round(2) : nil,
        approved: @rows.count { |row| row[:situation] == :approved },
        recovery: @rows.count { |row| row[:situation] == :recovery },
        without_grades: @rows.count { |row| row[:situation] == :without_grades }
      )
    end
  end

  def build_grades_pdf
    letterhead = Documents::Letterhead.new(current_professor)

    pdf = Prawn::Document.new(
      page_size: "A4",
      page_layout: :landscape,
      margin: 28
    ) do |document|
      letterhead.draw(
        document,
        title: "BOLETIM BIMESTRAL",
        subtitle: "#{@classroom.name} — #{@bimester}º Bimestre"
      )

      rows = [
        [
          "Aluno",
          "Média",
          "Recuperação",
          "Nota final",
          "Situação"
        ]
      ]

      @rows.each do |row|
        rows << [
          row[:student].name,
          format_score(row[:average]),
          format_score(row[:recovery]&.score),
          format_score(row[:exibida]),
          situation_label(row[:situation])
        ]
      end

      document.table(
        rows,
        width: document.bounds.width,
        header: true,
        row_colors: ["FFFFFF", "F5F7FB"],
        cell_style: {
          padding: 6,
          size: 9,
          borders: [:bottom],
          border_color: "E5E8F0"
        }
      ) do |table|
        table.row(0).background_color = "5B4BDB"
        table.row(0).text_color = "FFFFFF"
        table.row(0).font_style = :bold
      end
    end

    pdf
  ensure
    letterhead&.cleanup
  end

  def format_score(score)
    NumericScore.recorded?(score) ? format("%.1f", NumericScore.round_final(score)) : "—"
  end

  def situation_label(situation)
    {
      approved: "Aprovado",
      recovery: "Recuperação",
      without_grades: "Sem notas"
    }.fetch(situation)
  end

  def load_recovery_grades
    RecoveryGrade
      .where(
        classroom: @classroom,
        bimester: @bimester,
        student_id: @students.map(&:id)
      )
      .index_by(&:student_id)
  end
end