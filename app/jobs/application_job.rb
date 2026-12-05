class ApplicationJob < ActiveJob::Base
  around_perform do |_job, block|
    I18n.with_locale(:"pt-BR", &block)
  end
end
