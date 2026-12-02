require "test_helper"

class ResponsavelEmailTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  def load_fixtures(_config = ActiveRecord::Base)
    {}
  end

  setup do
    ENV["PORTAL_RESPONSAVEIS_ATIVO"] = "true"
    ENV["PORTAL_CONFIRMACAO_CANAL"] = "email"
    Aluno::SessionsController::LIMITE_DE_LOGIN.clear
    PortalResponsavel::SessionsController::LIMITE_DE_LOGIN.clear
    ActionMailer::Base.deliveries.clear
    @professor = Professor.create!(
      name: "Ana Souza",
      email: "mail-#{SecureRandom.hex(3)}@maestro.test",
      password: "password123",
      password_confirmation: "password123"
    )
    School.create!(professor: @professor, name: "Escola Estadual Modelo")
    serie = @professor.grade_levels.create!(name: "2º ano", active: true)
    curso = @professor.courses.create!(name: "Química", knowledge_area: "ciencias_da_natureza", active: true)
    @sala = @professor.classrooms.create!(
      name: "2ª F", school_year: Date.current.year, grade_level: serie, course: curso, active: true, portal_ativo: true
    )
    @maria = @professor.students.create!(name: "Maria José da Silva")
    Enrollment.create!(professor: @professor, student: @maria, classroom: @sala, enrolled_on: Date.current, status: "active")
    @maria.portal_account.update!(active: true)
  end

  teardown do
    ENV.delete("PORTAL_RESPONSAVEIS_ATIVO")
    ENV.delete("PORTAL_CONFIRMACAO_CANAL")
  end

  test "o e-mail leva o codigo e o acerto cria o vinculo" do
    abrir_convite
    post responsavel_convite_path(@convite.token), params: dados
    assert_includes response.body, "j***@gmail.com"
    assert_includes response.body, "caixa de spam"
    assert_not_includes response.body, "123456"
    mail = ActionMailer::Base.deliveries.last
    assert_equal [ "joana@gmail.com" ], mail.to
    codigo = mail.subject[/\d{6}/]
    assert_includes mail.text_part.body.to_s, codigo
    assert_includes mail.html_part.body.to_s, codigo
    assert_not_includes mail.text_part.body.to_s, "Maria"
    assert_not_includes mail.text_part.body.to_s, "Aluno"
    convite = GuardianInvitation.find_by!(token: @convite.token)
    assert convite.code_digest.present?
    assert_nil convite.codigo_texto

    post responsavel_confirmar_convite_path(@convite.token), params: { codigo: "000000" }
    assert_includes response.body, "Código incorreto."

    post responsavel_confirmar_convite_path(@convite.token), params: { codigo: codigo }
    assert_redirected_to responsavel_entrar_path(cadastro: "confirmado")
    follow_redirect!
    assert_equal 1, response.body.scan("Cadastro confirmado.").size
    conta = Responsavel.find_by!(cpf: "52998224725")
    assert_equal "joana@gmail.com", conta.email
    assert_equal @maria.portal_account_id, conta.portal_account_ids.sole

    assert_no_difference "Responsavel.count" do
      post responsavel_confirmar_convite_path(@convite.token), params: { codigo: codigo }
    end
    assert_includes response.body, "Convite já usado"

    sign_in @professor
    get student_path(@maria)
    assert_includes response.body, "j***@gmail.com"
    assert_includes response.body, "***.982.247-**"
  end

  test "codigo vencido muitas tentativas e reenvio antes de 60 segundos" do
    abrir_convite
    inicio = Time.current
    travel_to inicio do
      post responsavel_convite_path(@convite.token), params: dados
    end
    codigo = ActionMailer::Base.deliveries.last.subject[/\d{6}/]

    travel_to inicio + 16.minutes do
      post responsavel_confirmar_convite_path(@convite.token), params: { codigo: codigo }
      assert_includes response.body, "venceu"
      post responsavel_reenviar_convite_path(@convite.token)
      post responsavel_reenviar_convite_path(@convite.token)
      assert_includes response.body, "Espere 60 segundos"
    end
    novo = ActionMailer::Base.deliveries.last.subject[/\d{6}/]
    5.times do
      post responsavel_confirmar_convite_path(@convite.token), params: { codigo: "111111" }
    end
    post responsavel_confirmar_convite_path(@convite.token), params: { codigo: novo }
    assert_includes response.body, "Muitas tentativas"
    assert_nil GuardianInvitation.find_by!(token: @convite.token).used_at
  end

  test "falha de envio mostra mensagem amigavel" do
    abrir_convite
    original = Responsaveis::Correio.method(:entregar)
    Responsaveis::Correio.define_singleton_method(:entregar) { |**| false }
    post responsavel_convite_path(@convite.token), params: dados
    assert_includes response.body, "Não conseguimos enviar o e-mail agora"
    assert_nil GuardianInvitation.find_by!(token: @convite.token).code_digest
  ensure
    Responsaveis::Correio.define_singleton_method(:entregar, original) if original
  end

  test "esqueci a senha nao revela cpf e o get nao troca o codigo" do
    abrir_convite
    post responsavel_convite_path(@convite.token), params: dados
    codigo = ActionMailer::Base.deliveries.last.subject[/\d{6}/]
    post responsavel_confirmar_convite_path(@convite.token), params: { codigo: codigo }

    post responsavel_esqueci_path, params: { cpf: "00000000000" }
    assert_redirected_to responsavel_esqueci_path
    follow_redirect!
    inexistente = response.body
    reset!

    post responsavel_esqueci_path, params: { cpf: "529.982.247-25" }
    assert_redirected_to responsavel_esqueci_path
    follow_redirect!
    assert_equal 1, response.body.scan(PortalResponsavel::PasswordResetsController::AVISO).size
    assert_equal 1, inexistente.scan(PortalResponsavel::PasswordResetsController::AVISO).size
    assert_not_includes response.body, "joana@gmail.com"
    digest = Responsavel.find_by!(cpf: "52998224725").reset_code_digest
    get responsavel_esqueci_path
    assert_equal digest, Responsavel.find_by!(cpf: "52998224725").reset_code_digest

    enviado = ActionMailer::Base.deliveries.last.subject[/\d{6}/]
    post responsavel_verificar_esqueci_path, params: { codigo: enviado }
    assert_redirected_to responsavel_esqueci_path
    follow_redirect!
    assert_includes response.body, "Escolha a nova senha"
    post responsavel_confirmar_esqueci_path, params: { senha: "nova123", senha_confirmacao: "nova123" }
    assert_redirected_to responsavel_entrar_path
  end

  test "outro cpf desfaz o pedido e o codigo certo troca a senha" do
    cadastrar_joana
    inicio = Time.current

    travel_to inicio do
      post responsavel_esqueci_path, params: { cpf: "00000000000" }
      follow_redirect!
      assert_includes response.body, "Usar outro CPF"
      assert_select "input#codigo"

      get responsavel_outro_esqueci_path
      assert_redirected_to responsavel_esqueci_path
      follow_redirect!
      assert_select "input#cpf"
      assert_select "input#codigo", count: 0

      post responsavel_esqueci_path, params: { cpf: "529.982.247-25" }
      follow_redirect!
    end
    codigo = ActionMailer::Base.deliveries.last.subject[/\d{6}/]
    post responsavel_verificar_esqueci_path, params: { codigo: codigo }
    follow_redirect!
    assert_includes response.body, "Escolha a nova senha"
    post responsavel_confirmar_esqueci_path, params: { senha: "nova123", senha_confirmacao: "nova123" }
    assert_redirected_to responsavel_entrar_path

    post responsavel_entrar_path, params: { cpf: "529.982.247-25", senha: "nova123" }
    assert_redirected_to responsavel_root_path
  end

  test "o pedido de senha expira em 15 minutos sem gerar outro codigo" do
    cadastrar_joana
    inicio = Time.current
    travel_to inicio do
      post responsavel_esqueci_path, params: { cpf: "529.982.247-25" }
      follow_redirect!
    end
    digest = Responsavel.find_by!(cpf: "52998224725").reset_code_digest
    enviados = ActionMailer::Base.deliveries.size

    travel_to inicio + 16.minutes do
      get responsavel_esqueci_path
      assert_select "input#cpf"
      assert_select "input#codigo", count: 0
    end
    assert_equal digest, Responsavel.find_by!(cpf: "52998224725").reset_code_digest
    assert_equal enviados, ActionMailer::Base.deliveries.size
  end

  test "producao nao grava o codigo e mascara o e-mail" do
    io = StringIO.new
    logger_original = Rails.logger
    Rails.logger = ActiveSupport::Logger.new(io)
    classe = Responsaveis::Correio.singleton_class
    classe.class_eval do
      alias_method :exibir_codigo_original, :exibir_codigo_no_log?
      define_method(:exibir_codigo_no_log?) { true }
    end
    Responsaveis::Correio.entregar(email: "joana@gmail.com", codigo: "123456")
    assert_includes io.string, "123456"
    io.truncate(0)
    io.rewind

    classe.class_eval do
      define_method(:exibir_codigo_no_log?) { false }
    end
    Responsaveis::Correio.entregar(email: "joana@gmail.com", codigo: "123456")

    assert_not_includes io.string, "123456"
    assert_includes io.string, "j***@gmail.com"
    assert_not_includes io.string, "joana@gmail.com"
  ensure
    Rails.logger = logger_original if logger_original
    if classe
      classe.class_eval { alias_method :exibir_codigo_no_log?, :exibir_codigo_original }
    end
  end

  test "canal email mostra o campo de e-mail no cadastro" do
    convite = GuardianInvitation.abrir_para(@maria.portal_account)[:convite]

    get responsavel_convite_path(convite.token)

    assert_response :success
    assert_includes response.body, 'id="email"'
    assert_includes response.body, "E-mail"
    assert_includes response.body, "Vamos confirmar com um código antes de criar o vínculo."
    assert_not_includes response.body, "Vamos confirmar o WhatsApp"
    assert_includes response.body, "WhatsApp (opcional)"
  end

  private

  def cadastrar_joana
    abrir_convite
    post responsavel_convite_path(@convite.token), params: dados
    codigo = ActionMailer::Base.deliveries.last.subject[/\d{6}/]
    post responsavel_confirmar_convite_path(@convite.token), params: { codigo: codigo }
    assert_redirected_to responsavel_entrar_path(cadastro: "confirmado")
  end

  def abrir_convite
    post aluno_entrar_path, params: { nome: @maria.name, senha: "silva" }
    patch aluno_trocar_senha_path, params: { senha: "segredo1", senha_confirmacao: "segredo1" }
    follow_redirect!
    post aluno_convites_responsavel_path
    @convite = GuardianInvitation.order(:id).last
    assert @convite, "convite nao criado: #{response.status} #{response.location} #{response.body.to_s[0, 200]}"
  end

  def dados
    {
      nome: "Joana Silva",
      cpf: "529.982.247-25",
      email: "joana@gmail.com",
      whatsapp: "83900000002",
      parentesco: "mãe",
      senha: "segredo1",
      senha_confirmacao: "segredo1"
    }
  end
end
