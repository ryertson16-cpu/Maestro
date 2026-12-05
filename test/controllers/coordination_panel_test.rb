require "test_helper"

class Coordination::PanelsControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  def load_fixtures(_config = ActiveRecord::Base)
    {}
  end

  setup do
    @professor = Professor.create!(
      name: "Coord",
      email: "coord-#{SecureRandom.hex(3)}@maestro.test",
      password: "password123",
      password_confirmation: "password123"
    )
    @professor.create_school!(name: "ECIT Painel")
    sign_in @professor
  end

  test "sem o papel a coordenacao volta para as configuracoes" do
    get coordenacao_path

    assert_redirected_to settings_path
  end

  test "coordenacao exporta o pdf da reuniao" do
    @professor.update!(coordinator: true)

    get coordenacao_path(format: :pdf)

    assert_response :success
    assert_equal "application/pdf", response.media_type
    assert response.body.start_with?("%PDF")
  end
end
