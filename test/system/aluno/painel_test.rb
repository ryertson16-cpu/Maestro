require "application_system_test_case"
require "open3"

class Aluno::PainelSystemTest < ApplicationSystemTestCase
  def load_fixtures(_config = ActiveRecord::Base)
    {}
  end

  setup do
    Aluno::SessionsController::LIMITE_DE_LOGIN.clear
    @professor = Professor.create!(
      name: "Ana Souza",
      email: "sistema-#{SecureRandom.hex(3)}@maestro.test",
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
    aula = @professor.lessons.create!(classroom: @sala, course: curso, lesson_date: Date.current - 2, theme: "Ácidos")
    Activity.create!(lesson: aula, title: "Lista do 1º", activity_type: "Lista de exercícios", due_date: Date.current + 4, bimester: 1, weight: 1, visible_to_students: true)
    Activity.create!(lesson: aula, title: "Lista do 2º", activity_type: "Lista de exercícios", due_date: Date.current + 5, bimester: 2, weight: 1, visible_to_students: true)
    entregue = Activity.create!(lesson: aula, title: "Trabalho entregue", activity_type: "Trabalho em grupo", due_date: Date.current - 1, bimester: 1, weight: 1, visible_to_students: true)
    ActivitySubmission.create!(activity: entregue, student: @maria, professor: @professor, score: 8, submitted_on: Date.current - 1)
  end

  test "filtro esconde atividades e o calendario mostra o mes" do
    skip "chromedriver não sobe neste ambiente (falta libnss3)" unless chromedriver_abre?

    visit aluno_entrar_path
    fill_in "Nome completo", with: @maria.name
    fill_in "Senha", with: "silva"
    click_button "Entrar"
    fill_in "Nova senha", with: "segredo1"
    fill_in "Confirme a senha", with: "segredo1"
    click_button "Salvar senha"

    visit "#{aluno_root_path}#atividades"
    assert_text "Lista do 1º"
    assert_text "Lista do 2º"
    find("select[data-filtro='bimestre']").select "2º"
    assert_no_text "Lista do 1º"
    assert_text "Lista do 2º"
    assert_no_selector "h3", text: "Entregues"

    visit "#{aluno_root_path}#calendario"
    meses = %w[Janeiro Fevereiro Março Abril Maio Junho Julho Agosto Setembro Outubro Novembro Dezembro]
    assert_selector "[data-mes-titulo]", text: "#{meses[Date.current.month - 1]} #{Date.current.year}"
    assert_selector ".portal-dia", text: "1"
    assert_selector ".portal-dia", text: Date.current.day.to_s
  end

  private

  def chromedriver_abre?
    bin = Dir[File.expand_path("~/.cache/selenium/chromedriver/**/chromedriver")].first
    return false if bin.blank?

    saida, = Open3.capture2("ldd", bin)
    !saida.include?("not found")
  end
end
