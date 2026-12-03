module PortalAccounts
  class Vincular
    RANK = {
      nil => 0,
      "nome_escola" => 1,
      "nome_turma" => 2,
      "siage_turma" => 3,
      "manual" => 4
    }.freeze

    def self.call(student)
      new(student).call
    end

    def self.todos!
      catalogo = Student.includes(
        professor: :school,
        enrollments: { classroom: [ :grade_level, :siage_classroom_bindings ] }
      ).to_a
      conflitos = []
      2.times do
        catalogo.each do |student|
          conflitos << student.id if new(student, catalogo: catalogo).call == :conflict
        end
      end
      conflitos.uniq
    end

    def self.criar_manual!(student)
      aluno = carregar(student)
      return aluno.portal_account if aluno.portal_link_method == "manual" && aluno.portal_account_id.present?

      conta = criar_conta(aluno)
      new(aluno).ligar(aluno, conta, "manual", force: true)
      PortalAccounts::Acesso.liberar_conta_se_turma_ativa!(aluno.reload)
      conta
    end

    def self.vincular_manual!(student, account)
      aluno = carregar(student)
      raise ArgumentError, "a conta não é desta pessoa" if account.login_normalizado != Nome.login(aluno.name)

      new(aluno).ligar(aluno, account, "manual", force: true)
      account
    end

    def self.carregar(student)
      Student.includes(professor: :school, enrollments: { classroom: [ :grade_level, :siage_classroom_bindings ] }).find(student.id)
    end

    def self.para_turma!(classroom)
      ids = Student.joins(:enrollments)
                   .where(enrollments: { classroom_id: classroom.id, status: "active" })
                   .where(portal_account_id: nil)
                   .distinct
                   .pluck(:id)
      criadas = 0
      ids.each do |id|
        antes = PortalAccount.count
        call(Student.find(id))
        criadas += [ PortalAccount.count - antes, 0 ].max
      end
      pendentes = Student.joins(:enrollments)
                         .where(enrollments: { classroom_id: classroom.id, status: "active" })
                         .where(portal_account_id: nil)
                         .distinct
                         .count
      { criadas: criadas, pendentes: pendentes }
    end

    def self.criar_conta(student)
      conta = PortalAccount.new(
        full_name: student.name,
        login_normalizado: Nome.login(student.name),
        school_key: Nome.school_key(student.professor&.school&.name),
        password: Nome.senha_inicial(student.name),
        must_change_password: true,
        active: false
      )
      return conta if conta.save

      raise "Não criei a conta de #{student.name} (id #{student.id}): #{conta.errors.full_messages.join(', ')}"
    end

    def initialize(student, catalogo: nil)
      @student = student
      @catalogo = catalogo
    end

    def call
      @student = @catalogo ? @student : self.class.carregar(@student)
      return :skipped if manual?(@student)

      login = Nome.login(@student.name)
      return :pending if login.blank?

      school_key = Nome.school_key(@student.professor.school&.name)
      siage = tentar_siage(login)
      return siage if siage == :linked || siage == :conflict
      if siage == :ambiguous
        desfazer_conta_automatica_sola
        return :pending
      end

      pares = pares_nome_turma(login, school_key)
      if pares.size > 1
        desfazer_conta_automatica_sola
        return :pending
      end
      return unir([ @student, pares.first ], "nome_turma") if pares.size == 1

      outra = conta_outro_ano(login, school_key)
      if outra == :ambiguous
        desfazer_conta_automatica_sola
        return :pending
      end
      return ligar(@student, outra, "nome_escola") if outra.is_a?(PortalAccount)

      if nomes_parecidos?(login, school_key)
        return :pending
      end

      if @student.portal_account_id.present?
        sincronizar_conta_solo(login, school_key)
        return :linked
      end

      ligar(@student, self.class.criar_conta(@student), nil)
      :created
    end

    def ligar(student, account, metodo, force: false)
      if manual?(student) && !force
        return :skipped
      end

      if student.portal_account_id == account.id
        if force || (metodo.present? && rank(metodo) > rank(student.portal_link_method))
          student.update_columns(portal_link_method: metodo, updated_at: Time.current)
        end
        return :linked
      end

      return :conflict unless force || pode_mover?(student)

      anterior = student.portal_account_id
      student.update_columns(
        portal_account_id: account.id,
        portal_link_method: metodo,
        updated_at: Time.current
      )
      descartar_se_vazia(anterior, account.id)
      :linked
    end

    private

    def manual?(student)
      student.portal_link_method == "manual" && student.portal_account_id.present?
    end

    def rank(metodo)
      RANK.fetch(metodo, 0)
    end

    def pode_mover?(student)
      return true if student.portal_account_id.blank?
      return false if student.portal_link_method == "manual"

      Student.where(portal_account_id: student.portal_account_id).where.not(id: student.id).none?
    end

    def tentar_siage(login)
      ids = chaves_siage(@student)
      return nil if ids.empty?

      grupos = ids.filter_map { |turma_id| grupo_siage(turma_id, login) }
      return :ambiguous if grupos.include?(:ambiguous)

      grupos = grupos.select { |grupo| grupo.size > 1 }
      return nil if grupos.empty?
      return :ambiguous if grupos.map { |grupo| grupo.map(&:id).sort }.uniq.size > 1

      unir(grupos.first, "siage_turma")
    end

    def grupo_siage(turma_id, login)
      alunos = if @catalogo
        @catalogo.select { |aluno| chaves_siage(aluno).include?(turma_id) && Nome.login(aluno.name) == login }
      else
        Student
          .joins(enrollments: { classroom: :siage_classroom_bindings })
          .where(enrollments: { status: "active" })
          .where(siage_classroom_bindings: { siage_turma_id: turma_id })
          .distinct
          .to_a
          .select { |aluno| Nome.login(aluno.name) == login }
      end
      return nil if alunos.empty?
      return :ambiguous if alunos.group_by(&:professor_id).any? { |_, lista| lista.size > 1 }

      alunos
    end

    def pares_nome_turma(login, school_key)
      return [] if school_key.blank? || chaves_siage(@student).any?

      chaves = chaves_turma(@student)
      return [] if chaves.empty?

      alunos = if @catalogo
        @catalogo
      else
        professor_ids = School.all.select { |escola| Nome.school_key(escola.name) == school_key }.map(&:professor_id)
        Student.where(professor_id: professor_ids).includes(professor: :school, enrollments: { classroom: :grade_level }).to_a
      end

      alunos.select do |aluno|
        aluno.id != @student.id &&
          chaves_siage(aluno).empty? &&
          Nome.school_key(aluno.professor&.school&.name) == school_key &&
          Nome.login(aluno.name) == login &&
          (chaves_turma(aluno) & chaves).any?
      end
    end

    def chaves_siage(student)
      student.enrollments.select { |enrollment| enrollment.status == "active" }.flat_map do |enrollment|
        Array(enrollment.classroom&.siage_classroom_bindings).filter_map { |binding| binding.siage_turma_id.presence }
      end.uniq
    end

    def conta_outro_ano(login, school_key)
      return nil if school_key.blank?

      contas = PortalAccount.where(login_normalizado: login, school_key: school_key).where.not(id: @student.portal_account_id).to_a
      return nil if contas.empty?
      return :ambiguous if contas.size > 1

      conta = contas.first
      anos_aluno = anos_de(@student)
      anos_conta = Student.where(portal_account_id: conta.id).includes(enrollments: :classroom).flat_map { |aluno| anos_de(aluno) }.uniq
      return nil if anos_aluno.empty? || anos_conta.empty?
      return nil if (anos_aluno & anos_conta).any?

      conta
    end

    def unir(peers, metodo)
      peers = peers.compact.uniq(&:id)
      contas = PortalAccount.where(id: peers.filter_map(&:portal_account_id)).to_a
      if contas.any? { |conta| Student.where(portal_account_id: conta.id).where.not(id: peers.map(&:id)).exists? }
        return :conflict
      end

      ancoras = peers.select { |aluno| aluno.portal_link_method == "manual" && aluno.portal_account_id.present? }
                     .map(&:portal_account_id).uniq
      return :conflict if ancoras.size > 1

      keeper = contas.find { |conta| conta.id == ancoras.first } if ancoras.any?
      keeper ||= contas.min_by(&:id)
      keeper ||= self.class.criar_conta(peers.first)
      resultados = peers.map { |aluno| ligar(aluno, keeper, metodo) }
      resultados.include?(:conflict) ? :conflict : :linked
    end

    def desfazer_conta_automatica_sola
      desfazer_conta_automatica_sola_de(@student)
    end

    def desfazer_conta_automatica_sola_de(aluno)
      return if aluno.portal_account_id.blank?
      return if aluno.portal_link_method.present?
      return if Student.where(portal_account_id: aluno.portal_account_id).where.not(id: aluno.id).exists?

      anterior = aluno.portal_account_id
      aluno.update_columns(portal_account_id: nil, portal_link_method: nil, updated_at: Time.current)
      descartar_se_vazia(anterior, nil)
    end

    def nomes_parecidos?(login, school_key)
      parecidos = alunos_no_mesmo_contexto.select do |aluno|
        outro = Nome.login(aluno.name)
        aluno.id != @student.id && nome_incompleto?(login, outro) && mesmo_contexto?(aluno, school_key)
      end
      return false if parecidos.empty?

      (parecidos + [ @student ]).each { |aluno| desfazer_conta_automatica_sola_de(aluno) }
      true
    end

    def nome_incompleto?(esquerda, direita)
      a = Nome.tokens_de_pessoa(esquerda)
      b = Nome.tokens_de_pessoa(direita)
      return false if a.empty? || b.empty? || a == b

      Nome.prefixo_de_tokens?(a, b) || Nome.prefixo_de_tokens?(b, a)
    end

    def alunos_no_mesmo_contexto
      return @catalogo if @catalogo

      ids = chaves_siage(@student)
      chaves = chaves_turma(@student)
      alunos = []
      if ids.any?
        alunos.concat(
          Student.joins(enrollments: { classroom: :siage_classroom_bindings })
                 .where(enrollments: { status: "active" })
                 .where(siage_classroom_bindings: { siage_turma_id: ids })
                 .includes(professor: :school, enrollments: { classroom: [ :grade_level, :siage_classroom_bindings ] })
                 .distinct
                 .to_a
        )
      end
      if chaves.any?
        alunos.concat(
          Student.where(professor_id: @student.professor_id)
                 .or(Student.where(professor_id: professores_da_escola))
                 .includes(professor: :school, enrollments: { classroom: [ :grade_level, :siage_classroom_bindings ] })
                 .to_a
        )
      end
      alunos.uniq
    end

    def professores_da_escola
      chave = Nome.school_key(@student.professor&.school&.name)
      return [] if chave.blank?

      School.all.select { |escola| Nome.school_key(escola.name) == chave }.map(&:professor_id)
    end

    def mesmo_contexto?(aluno, school_key)
      ids = chaves_siage(@student)
      outros = chaves_siage(aluno)
      return true if ids.any? && (outros & ids).any?
      return false if ids.any? && outros.any?

      return false if school_key.blank?
      return false unless Nome.school_key(aluno.professor&.school&.name) == school_key

      (chaves_turma(aluno) & chaves_turma(@student)).any?
    end

    def sincronizar_conta_solo(login, school_key)
      conta = @student.portal_account
      return if conta.blank?
      return if Student.where(portal_account_id: conta.id).where.not(id: @student.id).exists?
      return if conta.full_name == @student.name && conta.login_normalizado == login && conta.school_key == school_key

      conta.update!(full_name: @student.name, login_normalizado: login, school_key: school_key)
    end

    def chaves_turma(student)
      student.enrollments.select { |enrollment| enrollment.status == "active" }.filter_map do |enrollment|
        room = enrollment.classroom
        next if room.blank? || room.grade_level.blank?

        [ room.school_year, Nome.login(room.grade_level.name), Nome.login(room.name) ]
      end
    end

    def anos_de(student)
      student.enrollments.select { |enrollment| enrollment.status == "active" }.filter_map { |enrollment| enrollment.classroom&.school_year }
    end

    def descartar_se_vazia(anterior_id, keeper_id)
      return if anterior_id.blank? || anterior_id == keeper_id
      return if Student.where(portal_account_id: anterior_id).exists?

      PortalAccount.find_by(id: anterior_id)&.destroy
    end
  end
end
