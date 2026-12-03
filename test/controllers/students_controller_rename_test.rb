require "test_helper"

class StudentsControllerRenameTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  def load_fixtures(_config = ActiveRecord::Base)
    {}
  end

  setup do
    @professor = Professor.create!(
      name: "Ana Souza",
      email: "ficha-#{SecureRandom.hex(3)}@maestro.test",
      password: "password123",
      password_confirmation: "password123"
    )
    serie = @professor.grade_levels.create!(name: "2º ano", active: true)
    curso = @professor.courses.create!(name: "Química", knowledge_area: "matematica", active: true)
    @sala = @professor.classrooms.create!(
      name: "2ª F",
      school_year: Date.current.year,
      grade_level: serie,
      course: curso,
      active: true
    )
    @professor.siage_classroom_bindings.create!(
      classroom: @sala,
      course: curso,
      siage_turma_id: "turma-2f",
      turma_name: "2ª F",
      componente: "Química"
    )
    @aluno = matricular("JOELYSON")
    matricular("ANA MARTINS")
    sign_in @professor
  end

  test "editar o nome na ficha atualiza o login da conta sozinha" do
    conta = @aluno.portal_account
    assert conta.must_change_password?
    assert conta.authenticate("joelyson")

    patch student_path(@aluno), params: {
      student: { name: "JOELYSONN MARTINS ALMEIDA", registration_number: "", series: "", active: "1" }
    }

    assert_redirected_to student_path(@aluno)
    @aluno.reload
    conta.reload
    assert_equal "JOELYSONN MARTINS ALMEIDA", @aluno.name
    assert_equal "joelysonn martins almeida", conta.login_normalizado
    assert_equal conta.id, @aluno.portal_account_id
    assert conta.authenticate("almeida")
    assert conta.must_change_password?
  end

  test "editar o nome nao reescreve uma conta compartilhada" do
    outro = matricular("OUTRO ALUNO")
    conta = @aluno.portal_account
    outro.update_columns(portal_account_id: conta.id)

    patch student_path(@aluno), params: {
      student: { name: "JOELYSONN MARTINS ALMEIDA", registration_number: "", series: "", active: "1" }
    }

    assert_equal "JOELYSONN MARTINS ALMEIDA", @aluno.reload.name
    assert_equal "joelyson", conta.reload.login_normalizado
    assert conta.authenticate("joelyson")
  end

  private

  def matricular(nome)
    aluno = @professor.students.create!(name: nome)
    Enrollment.create!(
      professor: @professor,
      student: aluno,
      classroom: @sala,
      enrolled_on: Date.current,
      status: "active"
    )
    aluno
  end
end
