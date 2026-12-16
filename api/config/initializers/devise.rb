require "devise/orm/active_record"

Devise.setup do |config|
  config.password_length = 12..72
  config.stretches = Rails.env.test? ? 1 : 12
  config.reset_password_within = 2.hours
  config.mailer = "PasswordMailer"
end
