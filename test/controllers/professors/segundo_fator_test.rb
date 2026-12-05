require "test_helper"

class Professors::SegundoFatorTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  def load_fixtures(_config = ActiveRecord::Base)
    {}
  end

  setup do
    @professor = Professor.create!(
      name: "Ana Souza",
      email: "fator-#{SecureRandom.hex(3)}@maestro.test",
      password: "password123",
      password_confirmation: "password123"
    )
    ActionMailer::Base.deliveries.clear
  end

  test "a senha leva ao codigo e o codigo abre a conta" do
    post professor_session_path, params: {
      professor: { email: @professor.email, password: "password123" }
    }

    assert_redirected_to professor_second_factor_path
    follow_redirect!
    assert_match(/código/i, response.body)

    mail = ActionMailer::Base.deliveries.last
    texto = mail.text_part&.body&.to_s.presence || mail.body.to_s
    codigo = texto[/\d{6}/]
    assert codigo.present?
    assert_includes mail.subject, codigo
    post professor_second_factor_path, params: { codigo: codigo, aceito: "1" }

    assert_redirected_to root_path
    assert AuditEvent.exists?(professor: @professor, action: "entrou")
    assert @professor.reload.terms_accepted_at.present?
  end

  test "conta que ja existe entra sem codigo" do
    @professor.update_column(:two_factor_required, false)

    post professor_session_path, params: {
      professor: { email: @professor.email, password: "password123" }
    }

    assert_redirected_to root_path
    assert_empty ActionMailer::Base.deliveries
  end

  test "codigo errado nao entra" do
    sign_in @professor
    Professors::SegundoFator.enviar!(@professor)

    post professor_second_factor_path, params: { codigo: "000000", aceito: "1" }

    assert_redirected_to professor_second_factor_path
    assert_not AuditEvent.exists?(professor: @professor, action: "entrou")
  end

  test "a ficha do aluno fica no historico" do
    sign_in @professor
    aluno = @professor.students.create!(name: "Maria Gabriela")

    get student_path(aluno)

    evento = AuditEvent.find_by!(professor: @professor, action: "viu_aluno", subject_id: aluno.id)
    assert_equal "Maria Gabriela", evento.details["nome"]
  end
end
