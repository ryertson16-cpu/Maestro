module PortalAluno
  class Resumo
    AVALIACOES = [ "Prova", "Atividade avaliativa", "Simulado ENEM" ].freeze

    def self.call(conta)
      new(conta).to_h
    end

    def self.disciplina(classroom)
      nome = classroom&.nome_da_disciplina.to_s
      return "Disciplina" if nome.blank? || nome == "Disciplina da turma"

      nome
    end

    def self.tema_exibicao(theme, disciplina)
      texto = theme.to_s.strip
      return if texto.blank?
      return if disciplina.present? && texto.casecmp?("Aula de #{disciplina}")
      return if texto.match?(/\AAula de componente( curricular)?\z/i)

      texto
    end

    def initialize(conta)
      @conta = conta
    end

    def to_h
      {
        frequencias: frequencias,
        notas: notas,
        a_fazer: classificadas[:fazer],
        atrasadas: classificadas[:atrasada],
        aguardando: classificadas[:aguardando],
        nao_realizadas: classificadas[:nao_realizada],
        nao_entregues: classificadas[:nao_entregue],
        entregues: classificadas[:entregue],
        calendario: calendario,
        agenda: agenda
      }
    end

    private

    def matriculas
      @matriculas ||= Enrollment.where(student_id: @conta.students.select(:id), status: "active")
                                .joins(:classroom)
                                .where(classrooms: { portal_ativo: true })
                                .includes(
                                  { attendance_records: :lesson },
                                  :student,
                                  professor: :school,
                                  classroom: [ :course, :bimester_settings, { school_course: :courses } ]
                                )
                                .order("classrooms.name")
                                .to_a
    end

    def frequencias
      matriculas.map do |matricula|
        registros = matricula.attendance_records.to_a
        foto = Attendance::Frequency.snapshot(registros)
        faltas = foto[:total].zero? ? nil : (foto[:absent].to_f / foto[:total] * 100).round(1)

        ocorrencias = registros.select { |registro| registro.absent? || registro.late? }
                               .sort_by(&:attendance_date)
                               .reverse
                               .map { |registro| ocorrencia(matricula, registro) }

        {
          matricula: matricula,
          foto: foto,
          faltas: faltas,
          alerta: alerta_de_falta(faltas),
          margem: margem_de_falta(foto),
          recentes: ocorrencias.first(5).map { |item| item[:registro] },
          ocorrencias: ocorrencias,
          periodos: periodos_de_frequencia(matricula, registros)
        }
      end
    end

    def periodos_de_frequencia(matricula, registros)
      grupos = registros.group_by { |registro| Siage.bimester_for_date(registro.attendance_date).to_i }
      ([ nil ] + (1..4).to_a).index_with do |bimestre|
        lista = bimestre.nil? ? registros : grupos[bimestre].to_a
        foto = Attendance::Frequency.snapshot(lista)
        faltas = foto[:total].zero? ? nil : (foto[:absent].to_f / foto[:total] * 100).round(1)
        {
          foto: foto,
          faltas: faltas,
          alerta: alerta_de_falta(faltas),
          margem: margem_de_falta(foto),
          ocorrencias: lista.select { |registro| registro.absent? || registro.late? }
                            .sort_by(&:attendance_date)
                            .reverse
                            .map { |registro| ocorrencia(matricula, registro) }
        }
      end
    end

    def ocorrencia(matricula, registro)
      {
        registro: registro,
        tema: tema_da(matricula, registro),
        bimestre: Siage.bimester_for_date(registro.attendance_date).to_i
      }
    end

    def tema_da(matricula, registro)
      disciplina = self.class.disciplina(matricula.classroom)
      direto = self.class.tema_exibicao(registro.lesson&.theme, disciplina)
      return direto if direto

      temas_por_dia[[ matricula.classroom_id, registro.attendance_date ]].each do |tema|
        util = self.class.tema_exibicao(tema, disciplina)
        return util if util
      end
      nil
    end

    def margem_de_falta(foto)
      return if foto[:total].zero?

      (foto[:total] * 0.25).floor - foto[:absent]
    end

    def temas_por_dia
      @temas_por_dia ||= Lesson.where(classroom_id: matriculas.map(&:classroom_id))
                               .pluck(:classroom_id, :lesson_date, :theme)
                               .each_with_object(Hash.new { |mapa, chave| mapa[chave] = [] }) do |(sala, data, tema), mapa|
        mapa[[ sala, data ]] << tema
      end
    end

    def alerta_de_falta(faltas)
      return if faltas.nil?
      return "vermelho" if faltas >= 25
      return "amarelo" if faltas >= 20

      nil
    end

    def notas
      matriculas.map do |matricula|
        bimestres = (1..4).map do |numero|
          atividades = Grades::BimesterScore.activities_for(matricula.classroom, numero)
          recuperacao = RecoveryGrade.find_by(
            student_id: matricula.student_id,
            classroom_id: matricula.classroom_id,
            bimester: numero
          )
          calculo = Grades::BimesterScore.new(
            student: matricula.student,
            activities: atividades,
            recovery: recuperacao
          )
          minimo = matricula.classroom.bimester_settings.find { |item| item.bimester == numero }&.minimum_score || 6
          fechado = matricula.classroom.bimester_settings.any? { |item| item.bimester == numero && item.closed? }
          final = calculo.final_score
          oficial = oficial_de(matricula, numero)
          exibida = Grades::MediaBimestral.exibida(oficial: oficial, caderno: final)
          previa = matricula.student.siage_preview(numero, classroom: matricula.classroom)

          {
            numero: numero,
            media: calculo.average,
            recuperacao: recuperacao&.score,
            final: final,
            exibida: exibida,
            oficial: oficial,
            previa: previa,
            minimo: minimo.to_d,
            abaixo: NumericScore.recorded?(exibida) && exibida < minimo.to_d,
            fechado: fechado,
            faltam: faltam_pontos(exibida, minimo),
            componentes: componentes_da_media(matricula, atividades)
          }
        end
        anual = Grades::ResultadoAnual.call(bimestres.map { |item| item[:exibida] })

        {
          matricula: matricula,
          bimestres: bimestres,
          media_parcial: anual[:media],
          resultado: anual[:resultado],
          nota_recuperacao: anual[:nota_recuperacao],
          ano_fechado: bimestres.all? { |item| item[:fechado] },
          situacao: bimestres.any? { |item| item[:abaixo] } ? "abaixo da média" : "em andamento"
        }
      end
    end

    def oficiais
      @oficiais ||= OfficialGrade.where(
        student_id: matriculas.map(&:student_id),
        classroom_id: matriculas.map(&:classroom_id)
      ).to_a
    end

    def oficial_de(matricula, numero)
      lista = oficiais.select { |nota| nota.student_id == matricula.student_id && nota.classroom_id == matricula.classroom_id && nota.bimester == numero }
      Grades::MediaBimestral.escolher(lista, matricula.classroom)
    end

    def faltam_pontos(nota, minimo)
      return unless NumericScore.recorded?(nota) && nota.to_d < minimo.to_d

      (minimo.to_d - nota.to_d).round(1)
    end

    def componentes_da_media(matricula, atividades)
      atividades.filter_map do |atividade|
        next unless atividade.counts_toward_average_for?(matricula.student)

        origem = atividade.replacing_version_for(matricula.student) || atividade
        next unless origem.visible_to_students?

        entrega = atividade.submission_for_average(matricula.student)
        {
          titulo: origem.title,
          nota: entrega&.score,
          peso: origem.weight,
          feedback: entrega&.feedback
        }
      end
    end

    def classificadas
      @classificadas ||= begin
        grupos = { fazer: [], atrasada: [], aguardando: [], nao_realizada: [], nao_entregue: [], entregue: [] }
        atividades_visiveis.each do |atividade|
          matricula = matricula_da(atividade)
          next if matricula.blank?
          next unless atividade.required_delivery_for?(matricula.student)

          entrega = entrega_de(atividade, matricula.student)
          grupos[faixa(atividade, entrega)] << { atividade: atividade, entrega: entrega, matricula: matricula }
        end
        grupos[:fazer].sort_by! { |item| item[:atividade].due_date }
        grupos[:atrasada].sort_by! { |item| item[:atividade].due_date }
        grupos[:aguardando].sort_by! { |item| item[:atividade].due_date }
        grupos[:nao_realizada].sort_by! { |item| item[:atividade].due_date }
        grupos[:nao_entregue].sort_by! { |item| item[:atividade].due_date }
        grupos[:entregue].sort_by! { |item| item[:entrega]&.submitted_on || item[:atividade].due_date }.reverse!
        grupos
      end
    end

    def calendario
      limite = Date.current + 30
      classificadas.values.flatten.select do |item|
        prazo = item[:atividade].due_date
        prazo.present? && prazo >= Date.current && prazo <= limite
      end.sort_by { |item| [ item[:atividade].due_date, item[:atividade].title ] }
    end

    def agenda
      prazos = classificadas.values.flatten.filter_map do |item|
        atividade = item[:atividade]
        next if atividade.due_date.blank?

        {
          data: atividade.due_date,
          titulo: atividade.title,
          disciplina: self.class.disciplina(item[:matricula].classroom),
          tipo: atividade.activity_type,
          prova: avaliacao?(atividade)
        }
      end
      salas = matriculas.map(&:classroom_id)
      aulas = Lesson.where(classroom_id: salas).filter_map do |aula|
        sala = matriculas.find { |item| item.classroom_id == aula.classroom_id }&.classroom
        disciplina = self.class.disciplina(sala)
        tema = self.class.tema_exibicao(aula.theme, disciplina)
        next if tema.blank?

        { data: aula.lesson_date, disciplina: disciplina, tema: tema }
      end
      sem_aula = SchoolCalendarDay.where(professor_id: matriculas.map(&:professor_id).uniq, kind: %w[holiday no_class planning]).map do |dia|
        { data: dia.day, rotulo: dia.kind_label, nome: dia.name }
      end

      { prazos: prazos, aulas: aulas, sem_aula: sem_aula }
    end

    def atividades_visiveis
      return [] if matriculas.empty?

      @atividades_visiveis ||= Activity.joins(:lesson)
                                       .where(lessons: { classroom_id: matriculas.map(&:classroom_id) }, visible_to_students: true)
                                       .includes(
                                         :activity_submissions,
                                         :activity_recipients,
                                         :lesson,
                                         adapted_versions: %i[activity_recipients activity_submissions]
                                       )
                                       .order(:due_date, :title)
                                       .to_a
    end

    def matricula_da(atividade)
      matriculas.find { |matricula| matricula.classroom_id == atividade.lesson.classroom_id }
    end

    def entrega_de(atividade, aluno)
      atividade.activity_submissions.find { |entrega| entrega.student_id == aluno.id }
    end

    def faixa(atividade, entrega)
      if NumericScore.recorded?(entrega&.score)
        return :nao_entregue if entrega.submitted_on.blank? && entrega.score.to_d.zero?

        return :entregue
      end
      return :nao_realizada if avaliacao?(atividade) && entrega&.missed_exam?
      return :aguardando if avaliacao?(atividade) && atividade.due_date < Date.current
      return :atrasada if atividade.due_date < Date.current

      :fazer
    end

    def avaliacao?(atividade)
      AVALIACOES.include?(atividade.activity_type)
    end
  end
end
