class BnccSkill < ApplicationRecord
  validates :code, presence: true, uniqueness: true
  validates :component, :stage, :description, presence: true

  def label
    "#{code} — #{description.truncate(90)}"
  end
end
