module Siage
  class OfficialGradeImporter
    Resultado = Struct.new(:gravados, :ignorados, :nomes, keyword_init: true)

    def initialize(professor:, import:, escolhas:)
      @professor = professor
      @import = import
      @escolhas = escolhas.to_h
    end

    def call
      preview = @import.preview
      gravados = 0
      ignorados = 0
      nomes = 0

      OfficialGrade.transaction do
        Array(preview["linhas"]).each do |linha|
          aluno = aluno_da(linha)
          if aluno.blank?
            ignorados += 1
            next
          end

          if linha["grupo"] == "nome_diferente" && corrigir_nome?(linha)
            corrigir_nome!(aluno, linha["siage_name"])
            nomes += 1
          end

          gravar!(aluno, linha)
          gravados += 1
        end
      end

      Resultado.new(gravados: gravados, ignorados: ignorados, nomes: nomes)
    end

    private

    def aluno_da(linha)
      aluno = if linha["grupo"] == "nome_diferente"
        id = @escolhas.dig(linha["key"], "student_id").presence
        id.present? ? Student.where(professor_id: @professor.id, id: id).first : nil
      elsif linha["student_id"].present?
        Student.where(professor_id: @professor.id, id: linha["student_id"]).first
      end
      return if aluno.blank?
      return unless Enrollment.exists?(student_id: aluno.id, classroom_id: @import.preview["classroom_id"], status: "active")

      aluno
    end

    def corrigir_nome?(linha)
      ActiveModel::Type::Boolean.new.cast(@escolhas.dig(linha["key"], "rename"))
    end

    def corrigir_nome!(aluno, nome_siage)
      antes = aluno.name
      conta = aluno.portal_account
      senha_inicial = conta&.must_change_password?
      aluno.update_columns(name: nome_siage, updated_at: Time.current)
      conta = PortalAccount.find_by(id: aluno.portal_account_id)
      redefiniu = false
      if conta && Student.where(portal_account_id: conta.id).where.not(id: aluno.id).none?
        conta.update!(full_name: nome_siage, login_normalizado: PortalAccounts::Nome.login(nome_siage))
        if senha_inicial
          conta.resetar_senha_inicial!
          redefiniu = true
        end
      end
      AuditEvent.create!(
        professor: @professor,
        action: "corrigir_nome_siage",
        subject_type: "Student",
        subject_id: aluno.id,
        details: {
          "antes" => antes,
          "depois" => nome_siage,
          "login" => aluno.portal_account&.login_normalizado,
          "senha_inicial_redefinida" => redefiniu
        }
      )
    end

    def gravar!(aluno, linha)
      valores = linha["values"].to_h { |campo, valor| [ campo, valor.nil? ? nil : BigDecimal(valor) ] }
      registro = OfficialGrade.find_or_initialize_by(
        student_id: aluno.id,
        classroom_id: @import.preview["classroom_id"],
        disciplina_key: OfficialGrade.chave(@import.preview["disciplina"]),
        bimester: @import.preview["bimester"]
      )
      registro.assign_attributes(
        valores.merge(
          disciplina: @import.preview["disciplina"],
          course_id: @import.preview["course_id"],
          source: "siage",
          imported_at: Time.current,
          imported_by_professor: @professor
        )
      )
      registro.save!
    end
  end
end