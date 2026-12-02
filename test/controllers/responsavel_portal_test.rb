require "test_helper"

class ResponsavelPortalTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers
  include Aluno::PainelHelper

  def load_fixtures(_config = ActiveRecord::Base)
    {}
  end

  setup do
    ENV["PORTAL_RESPONSAVEIS_ATIVO"] = "true"
    ENV["PORTAL_CONFIRMACAO_CANAL"] = "whatsapp"
    Aluno::SessionsController::LIMITE_DE_LOGIN.clear
    PortalResponsavel::SessionsController::LIMITE_DE_LOGIN.clear
    @professor = Professor.create!(
      name: "Ana Souza",
      email: "resp-#{SecureRandom.hex(3)}@maestro.test",
      password: "password123",
      password_confirmation: "password123"
    )
    School.create!(professor: @professor, name: "Escola Estadual Modelo")
    @serie = @professor.grade_levels.create!(name: "2º ano", active: true)
    @curso = @professor.courses.create!(name: "Química", knowledge_area: "ciencias_da_natureza", active: true)
    @sala = @professor.classrooms.create!(
      name: "2ª F",
      school_year: Date.current.year,
      grade_level: @serie,
      course: @curso,
      active: true,
      portal_ativo: true
    )
    @maria = matricular("Maria José da Silva")
    @pedro = matricular("Pedro Alves")
  end

  teardown do
    ENV.delete("PORTAL_RESPONSAVEIS_ATIVO")
    ENV.delete("PORTAL_CONFIRMACAO_CANAL")
  end

  test "convite exige senha trocada e ignora conta de outro aluno" do
    entrar_aluno(@maria)
    assert @maria.portal_account.must_change_password?

    assert_no_difference "GuardianInvitation.count" do
      post aluno_convites_responsavel_path, params: { portal_account_id: @pedro.portal_account_id }
    end
    assert_redirected_to aluno_trocar_senha_path

    trocar_senha
    assert_difference "GuardianInvitation.count", 1 do
      post aluno_convites_responsavel_path, params: { portal_account_id: @pedro.portal_account_id }
    end
    convite = GuardianInvitation.last
    assert_equal @maria.portal_account_id, convite.portal_account_id
    follow_redirect!
    assert_includes response.body, "Enviar pelo WhatsApp"
    assert_includes response.body, "wa.me"
    assert_includes response.body, "Copiar link"
  end

  test "a tela mostra o codigo e o whatsapp confirma o cadastro" do
    ENV["LIRA_WHATSAPP_NUMBER"] = "5583999990001"
    entrar_aluno(@maria)
    trocar_senha
    convite = criar_convite
    post responsavel_convite_path(convite.token), params: dados_joana
    frase = response.body[/MAESTRO \d{4}/]
    assert frase
    assert_includes response.body, "Confirmar pelo WhatsApp"
    assert_includes response.body, "(83) 99999-0000"
    assert_includes response.body, "wa.me/5583999990001?text=MAESTRO"
    assert_not_includes response.body, "Lira::Whatsapp"

    resposta = Responsaveis::WhatsappConfirmacao.tratar(wa_id: "5583999990000", texto: frase)
    assert_equal Responsaveis::WhatsappConfirmacao::CONFIRMADO, resposta
    get responsavel_status_convite_path(convite.token)
    assert_equal true, response.parsed_body["confirmado"]
    get responsavel_entrar_path(cadastro: "confirmado")
    assert_includes response.body, "Cadastro confirmado."
  ensure
    ENV.delete("LIRA_WHATSAPP_NUMBER")
  end

  test "nao reconheco remove o vinculo e derruba a sessao" do
    entrar_aluno(@maria)
    trocar_senha
    convite = criar_convite
    confirmar_dados(convite)
    post responsavel_entrar_path, params: { cpf: "52998224725", senha: "segredo1" }
    follow_redirect!
    assert_includes response.body, "Maria José da Silva"

    get aluno_root_path
    assert_includes response.body, "Joana Silva foi cadastrada como sua mãe"
    assert_includes response.body, "Remover Joana Silva como responsável? Ela perderá o acesso."
    vinculo = ResponsavelAluno.last
    delete aluno_responsavel_path(vinculo), params: { portal_account_id: @pedro.portal_account_id }
    assert_redirected_to aluno_root_path
    assert_nil ResponsavelAluno.find_by(id: vinculo.id)

    get responsavel_root_path
    assert_redirected_to responsavel_entrar_path
    follow_redirect!
    assert_includes response.body, "Sua sessão expirou."
  end

  test "limite de quatro e o mesmo cpf liga o segundo filho" do
    entrar_aluno(@maria)
    trocar_senha
    4.times do |indice|
      convite = criar_convite
      cpf = cpfs[indice]
      confirmar_dados(convite, cpf: cpf, nome: "Responsavel #{indice}")
    end
    assert_equal 4, @maria.portal_account.responsavel_alunos.count
    assert_no_difference "GuardianInvitation.count" do
      post aluno_convites_responsavel_path
    end
    assert_equal "Este aluno já tem 4 responsáveis.", flash[:alert]

    delete aluno_responsavel_path(@maria.portal_account.responsavel_alunos.last)
    entrar_aluno(@pedro)
    trocar_senha
    convite = criar_convite
    post responsavel_convite_path(convite.token), params: dados_joana.merge(portal_account_id: @maria.portal_account_id)
    assert_includes response.body, "Esta conta já existe"
    post responsavel_senha_convite_path(convite.token), params: { senha_conta: "errada", portal_account_id: @maria.portal_account_id }
    assert_includes response.body, "Senha incorreta."
    post responsavel_senha_convite_path(convite.token), params: { senha_conta: "segredo1", portal_account_id: @maria.portal_account_id }
    assert_redirected_to responsavel_entrar_path
    conta = Responsavel.find_by!(cpf: "52998224725")
    assert_equal [ @maria.portal_account_id, @pedro.portal_account_id ].sort, conta.portal_account_ids.sort

    post responsavel_entrar_path, params: { cpf: "52998224725", senha: "segredo1" }
    follow_redirect!
    assert_includes response.body, "Maria José da Silva"
    assert_includes response.body, "Pedro Alves"
  end

  test "ficha do professor lista mascarado e esqueci a senha usa o whatsapp" do
    entrar_aluno(@maria)
    trocar_senha
    convite = criar_convite
    confirmar_dados(convite)

    sign_in @professor
    get student_path(@maria)
    assert_includes response.body, "Joana Silva"
    assert_includes response.body, "mãe"
    assert_includes response.body, "(83) 99999-0000"
    assert_includes response.body, "***.982.247-**"
    assert_not_includes response.body, "52998224725"
    assert_not_includes response.body, "Cadastrar responsável"
    assert_not_includes response.body, "Senha inicial"

    get responsavel_entrar_path
    assert_includes response.body, "Entre com o seu CPF e a senha que você criou no cadastro."
  end

  test "esqueci a senha confirma pelo whatsapp e o get nao troca o codigo" do
    entrar_aluno(@maria)
    trocar_senha
    confirmar_dados(criar_convite)

    post responsavel_esqueci_path, params: { cpf: "529.982.247-25" }
    assert_redirected_to responsavel_esqueci_path
    follow_redirect!
    frase = response.body[/MAESTRO SENHA \d{4}/]
    assert frase
    assert_includes response.body, "window.location = \"#{responsavel_esqueci_path}\""

    get responsavel_esqueci_path
    assert_equal frase, response.body[/MAESTRO SENHA \d{4}/]
    conta = Responsavel.find_by!(cpf: "52998224725")
    assert_equal frase, conta.reset_codigo_texto

    assert_equal Responsaveis::WhatsappConfirmacao::SENHA_OK,
      Responsaveis::WhatsappConfirmacao.tratar(wa_id: "5583999990000", texto: frase)
    get responsavel_status_esqueci_path
    assert_equal true, response.parsed_body["verificado"]

    get responsavel_esqueci_path
    assert_includes response.body, "Escolha a nova senha"
    assert_equal frase, conta.reload.reset_codigo_texto

    post responsavel_confirmar_esqueci_path, params: { senha: "nova123", senha_confirmacao: "nova123" }
    assert_redirected_to responsavel_entrar_path
    post responsavel_entrar_path, params: { cpf: "52998224725", senha: "segredo1" }
    assert_response :unprocessable_entity
    post responsavel_entrar_path, params: { cpf: "52998224725", senha: "nova123" }
    assert_redirected_to responsavel_root_path
  end

  test "erro de senha mantem nome cpf whatsapp e parentesco" do
    entrar_aluno(@maria)
    trocar_senha
    convite = criar_convite
    post responsavel_convite_path(convite.token), params: dados_joana.merge(senha: "123", senha_confirmacao: "123")
    assert_response :unprocessable_entity
    assert_includes response.body, "Joana Silva"
    assert_includes response.body, "529.982.247-25"
    assert_includes response.body, "83999990000"
    assert_includes response.body, 'value="mãe" selected'
    assert_no_match(/id="senha"[^>]*value=/, response.body)
    assert_no_match(/id="senha_confirmacao"[^>]*value=/, response.body)
  end

  test "sem a variavel o convite fica escondido" do
    ENV.delete("PORTAL_RESPONSAVEIS_ATIVO")
    entrar_aluno(@maria)
    trocar_senha
    get aluno_root_path
    assert_not_includes response.body, "Cadastrar meu responsável"
    assert_no_difference "GuardianInvitation.count" do
      post aluno_convites_responsavel_path
    end
    assert_response :not_found
    get "/responsavel/convite/token-inexistente"
    assert_response :not_found
  end

  test "parentesco outro vira responsavel" do
    vinculo = ResponsavelAluno.new(parentesco: "outro", created_at: Time.zone.local(2026, 12, 2, 12))
    vinculo.build_responsavel(nome: "Alex Costa", cpf: "52998224725", password: "segredo1")
    assert_equal "Alex Costa foi cadastrado(a) como seu responsável em 02/12", aviso_responsavel(vinculo)
  end

  private

  def matricular(nome)
    aluno = @professor.students.create!(name: nome)
    Enrollment.create!(professor: @professor, student: aluno, classroom: @sala, enrolled_on: Date.current, status: "active")
    aluno.portal_account.update!(active: true)
    aluno
  end

  def entrar_aluno(aluno)
    post aluno_entrar_path, params: { nome: aluno.name, senha: "silva" } if aluno.name.include?("Silva")
    post aluno_entrar_path, params: { nome: aluno.name, senha: "alves" } if aluno.name.include?("Alves")
  end

  def trocar_senha
    patch aluno_trocar_senha_path, params: { senha: "segredo1", senha_confirmacao: "segredo1" }
    follow_redirect!
  end

  def criar_convite
    post aluno_convites_responsavel_path
    GuardianInvitation.order(:id).last
  end

  def dados_joana
    {
      nome: "Joana Silva",
      cpf: "529.982.247-25",
      whatsapp: "83999990000",
      parentesco: "mãe",
      senha: "segredo1",
      senha_confirmacao: "segredo1"
    }
  end

  def confirmar_dados(convite, cpf: "52998224725", nome: "Joana Silva")
    post responsavel_convite_path(convite.token), params: dados_joana.merge(cpf: cpf, nome: nome)
    frase = response.body[/MAESTRO \d{4}/]
    Responsaveis::WhatsappConfirmacao.tratar(wa_id: "5583999990000", texto: frase)
    frase
  end

  def cpfs
    [ "52998224725", cpf_de("111444777"), cpf_de("390533447"), cpf_de("286255878") ]
  end

  def cpf_de(base)
    numeros = base.chars.map(&:to_i)
    primeiro = Responsavel.digito(numeros)
    segundo = Responsavel.digito(numeros + [ primeiro ])
    (numeros + [ primeiro, segundo ]).join
  end
end
