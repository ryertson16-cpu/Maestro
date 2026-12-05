require "test_helper"

class Maestro::NoticeDeltaTest < ActiveSupport::TestCase
  def load_fixtures(_config = ActiveRecord::Base)
    {}
  end

  test "dois dias com os mesmos alunos nao geram aviso novo" do
    atual = { "ids" => [ "1", "2" ], "names" => { "1" => "Ana", "2" => "Bia" } }

    igual = Maestro::NoticeDelta.compare(atual, atual)
    outro = Maestro::NoticeDelta.compare(atual, { "ids" => [ "1", "2", "3" ], "names" => { "3" => "Caio" } })

    assert igual.same?
    assert_not outro.same?
    assert_equal [ "Caio" ], outro.entered.map { |entry| entry["name"] }
  end

  test "o mesmo total do siage nao gera aviso novo" do
    atual = { "pending" => 4, "failed" => 22 }

    assert Maestro::NoticeDelta.compare(atual, atual).same?
    assert_not Maestro::NoticeDelta.compare(atual, { "pending" => 4, "failed" => 19 }).same?
  end

  test "o primeiro aviso do tipo nao conta como repetido" do
    assert_not Maestro::NoticeDelta.compare(nil, { "ids" => [ "1" ], "names" => { "1" => "Ana" } }).same?
  end
end
