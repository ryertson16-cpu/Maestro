require "test_helper"

class Responsaveis::WhatsappConfirmacaoTest < ActiveSupport::TestCase
  def load_fixtures(_config = ActiveRecord::Base)
    {}
  end

  setup do
    Responsaveis::WhatsappConfirmacao::LIMITE.clear
    @professor = Professor.create!(
      name: "Ana Souza",
      email: "wa-#{SecureRandom.hex(3)}@maestro.test",
      password: "password123",
      password_confirmation: "password123"
    )
    School.create!(professor: @professor, name: "Escola Estadual Modelo")
    serie = @professor.grade_levels.create!(name: "2º ano", active: true)
    curso = @professor.courses.create!(name: "Química", knowledge_area: "ciencias_da_natureza", active: true)
    sala = @professor.classrooms.create!(
      name: "2ª F", school_year: Date.current.year, grade_level: serie, course: curso, active: true, portal_ativo: true
    )
    aluno = @professor.students.create!(name: "Maria José da Silva")
    Enrollment.create!(professor: @professor, student: aluno, classroom: sala, enrolled_on: Date.current, status: "active")
    aluno.portal_account.update!(active: true, must_change_password: false)
    @conta = aluno.portal_account
  end

  test "numero certo confirma e a mensagem nao entra na lira" do
    convite = convite_com("83999990000")
    chamado = false
    original = nil
    original = Lira::Whatsapp.method(:handle_incoming)
    Lira::Whatsapp.define_singleton_method(:handle_incoming) { |**| chamado = true }

    assert_no_difference "AgentMessage.count" do
      Lira::ProcessWhatsappJob.perform_now("5583999990000", convite.codigo_texto, "msg-1")
    end

    assert_not chamado
    assert convite.reload.used_at.present?
  ensure
    Lira::Whatsapp.define_singleton_method(:handle_incoming, original) if original
  end

  test "numero errado nao confirma" do
    convite = convite_com("83999990000")
    resposta = Responsaveis::WhatsappConfirmacao.tratar(wa_id: "5511988887777", texto: convite.codigo_texto)
    assert_equal Responsaveis::WhatsappConfirmacao::OUTRO_NUMERO, resposta
    assert_nil convite.reload.used_at
  end

  test "codigo expirado e codigo reutilizado" do
    convite = convite_com("83999990000")
    convite.update!(code_sent_at: 16.minutes.ago)
    resposta = Responsaveis::WhatsappConfirmacao.tratar(wa_id: "5583999990000", texto: convite.codigo_texto)
    assert_equal Responsaveis::WhatsappConfirmacao::EXPIRADO, resposta

    convite.update!(code_sent_at: Time.current)
    Responsaveis::WhatsappConfirmacao.tratar(wa_id: "5583999990000", texto: convite.codigo_texto)
    de_novo = Responsaveis::WhatsappConfirmacao.tratar(wa_id: "5583999990000", texto: convite.codigo_texto)
    assert_equal Responsaveis::WhatsappConfirmacao::REUTILIZADO, de_novo
    assert_equal 1, Responsavel.where(cpf: "52998224725").count
  end

  test "nono digito do celular ainda confirma" do
    convite = convite_com("83988887777")
    resposta = Responsaveis::WhatsappConfirmacao.tratar(wa_id: "558388887777", texto: "olá #{convite.codigo_texto}")
    assert_equal Responsaveis::WhatsappConfirmacao::CONFIRMADO, resposta
    assert convite.reload.used_at.present?
  end

  test "whatsapp da tela sai formatado" do
    assert_equal "(83) 90000-0002", Lira::Phone.formatado("83900000002")
    assert_equal "(83) 90000-0002", Lira::Phone.formatado("5583900000002")
  end

  test "mensagem comum segue para a lira" do
    assert_nil Responsaveis::WhatsappConfirmacao.tratar(wa_id: "5583999990000", texto: "quais são minhas turmas?")
  end

  private

  def convite_com(whatsapp)
    convite = GuardianInvitation.abrir_para(@conta).fetch(:convite)
    convite.update!(
      nome: "Joana Silva",
      cpf: "52998224725",
      whatsapp: whatsapp,
      parentesco: "mãe",
      password: "segredo1",
      codigo_texto: "MAESTRO 4831",
      code_sent_at: Time.current
    )
    convite
  end
end
