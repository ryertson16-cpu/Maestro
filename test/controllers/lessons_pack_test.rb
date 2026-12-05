require "test_helper"

class LessonsPackTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  def load_fixtures(_config = ActiveRecord::Base)
    {}
  end

  setup do
    @professor = Professor.create!(
      name: "Ana Souza",
      email: "lesson-pack-#{SecureRandom.hex(4)}@maestro.test",
      password: "password123",
      password_confirmation: "password123"
    )
    grade = @professor.grade_levels.create!(name: "2º ano")
    @classroom = @professor.classrooms.create!(
      name: "2ª F",
      school_year: 2026,
      grade_level: grade,
      active: true
    )
    @lesson = @professor.lessons.create!(
      classroom: @classroom,
      lesson_date: Date.new(2026, 10, 12),
      theme: "Célula",
      content: "Organelas",
      has_activity: false
    )
    sign_in @professor
  end

  test "index shows copy pack button and receive form" do
    get lessons_path(classroom_id: @classroom.id)

    assert_response :success
    assert_select "button", text: "Copiar pacote"
    assert_select "span.status-badge.status-pending", text: "Pendente"
    assert_select "h2", text: "Histórico de aulas registradas"
    assert_select "h2", text: "Receber aulas de outro caderno"
    assert_select "form[action=?]", preview_lessons_path
    assert_match(/1 aula neste recorte/, response.body)
  end

  test "exports a lesson pack as json" do
    get export_lesson_path(@lesson, format: :json)

    assert_response :success
    payload = JSON.parse(response.body)
    assert_equal "maestro.lesson.pack", payload["format"]
    assert_equal "Célula", payload["lessons"].first["theme"]
  end

  test "imports a pasted lesson pack" do
    other = Professor.create!(
      name: "Outro",
      email: "other-#{SecureRandom.hex(4)}@maestro.test",
      password: "password123",
      password_confirmation: "password123"
    )
    pack = Lessons::Packager.new(lessons: [ @lesson ]).to_pretty_json
    sign_in other

    assert_difference -> { other.lessons.count }, 1 do
      post import_lessons_path, params: { pack: pack }
    end

    assert_redirected_to lessons_path
    follow_redirect!
    assert_match(/aula\(s\) recebida/, response.body)
  end

  test "filters the history by theme and kind" do
    get lessons_path(q: "celula")
    assert_response :success
    assert_match(/Célula/, response.body)
    assert_match(/1 aula neste recorte/, response.body)

    get lessons_path(q: "zzzz")
    assert_response :success
    assert_match(/Nenhuma aula neste filtro/, response.body)

    get lessons_path(tipo: "avaliacao")
    assert_response :success
    assert_match(/Nenhuma aula neste filtro/, response.body)
    assert_no_match(/Célula/, response.body)
  end

  test "preview lists unmatched students and does not import yet" do
    pack = {
      "format" => "maestro.lesson.pack",
      "lessons" => [
        {
          "theme" => "Célula",
          "lesson_date" => "2026-10-12",
          "classroom" => { "name" => "2ª F", "school_year" => 2026 },
          "attendance" => [ { "student_name" => "Aluno Fantasma", "status" => "absent" } ],
          "activity" => {
            "title" => "Lista",
            "questions" => [ { "prompt" => "Questão" } ],
            "submissions" => [ { "student_name" => "Aluno Fantasma", "score" => 8 } ]
          }
        }
      ]
    }.to_json

    assert_no_difference -> { Lesson.count } do
      post preview_lessons_path, params: { pack: pack }
    end

    assert_response :success
    assert_match(/Aluno Fantasma/, response.body)
    assert_select "input[type=submit][value=?]", "Confirmar importação"
  end
end
