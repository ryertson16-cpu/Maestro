require "test_helper"

class Siage::OfficialGradeReadingsControllerTest < ActionDispatch::IntegrationTest
  def load_fixtures(_config = ActiveRecord::Base)
    {}
  end

  setup do
    @professor = Professor.create!(
      name: "Ana Souza",
      email: "leitura-#{SecureRandom.hex(4)}@maestro.test",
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
      siage_turma_id: "turma-2f-local",
      turma_name: "2ª F",
      componente: "Química"
    )
    @token = Siage::ExtensionToken.generate(@professor)
  end

  test "recusa leitura sem autenticacao" do
    post siage_official_grade_readings_path, params: leitura, as: :json
    assert_response :unauthorized
    assert_equal 0, OfficialGradeImport.count
  end

  test "turma sem vinculo pede para trazer do SIAGE" do
    post siage_official_grade_readings_path,
         params: leitura.merge(siage_turma_id: "sem-vinculo"),
         headers: { "X-Maestro-Token" => @token },
         as: :json

    assert_response :unprocessable_entity
    assert_equal "Vincule esta turma em Trazer do SIAGE antes de importar notas.", response.parsed_body["error"]
    assert_equal 0, SiageShipment.where(kind: "official_grades").count
  end

  test "a segunda leitura da mesma turma substitui a pendente e registra no livro" do
    post siage_official_grade_readings_path,
         params: leitura,
         headers: { "X-Maestro-Token" => @token },
         as: :json

    assert_response :success
    assert_equal "pending_review", response.parsed_body["status"]
    assert_includes response.parsed_body["review_url"], "/siage/notas"
    assert_equal 1, @professor.official_grade_imports.where(status: "pending_review").count
    assert_equal 1, SiageShipment.where(professor: @professor, kind: "official_grades", bimester: 3).count
    busca = GradeFetchRequest.where(professor: @professor, bimester: 3, status: "ready").newest.first
    assert_equal "2ª F", busca.turma_name
    assert_equal "1 aluno", busca.message

    post siage_official_grade_readings_path,
         params: leitura.deep_merge(rows: [ leitura[:rows][0].merge(period_average: "8,0") ]),
         headers: { "X-Maestro-Token" => @token },
         as: :json

    assert_response :success
    assert_equal 1, @professor.official_grade_imports.where(status: "pending_review").count
    assert_equal "8,0", @professor.official_grade_imports.newest.first.payload["rows"][0]["period_average"]
    assert_equal 1, SiageShipment.where(professor: @professor, kind: "official_grades", bimester: 3).count
    assert_equal 2, GradeFetchRequest.where(professor: @professor, bimester: 3, status: "ready").count
  end

  private

  def leitura
    {
      siage_turma_id: "turma-2f-local",
      componente: "Química",
      bimester: 3,
      rows: [
        {
          name: "MARIA SILVA",
          unit1_score: "7,0",
          unit1_recovery: "",
          unit2_score: "0,0",
          unit2_recovery: "",
          unit3_score: "6,0",
          unit3_recovery: "7,0",
          global_recovery: "",
          period_average: "6,5"
        }
      ]
    }
  end
end