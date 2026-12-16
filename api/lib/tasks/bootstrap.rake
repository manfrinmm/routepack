namespace :routepack do
  desc "Cria a empresa e sua primeira conta de administrador"
  task bootstrap: :environment do
    name = ENV.fetch("ROUTEPACK_ORGANIZATION")
    email = ENV.fetch("ROUTEPACK_ADMIN_EMAIL")
    password = ENV.fetch("ROUTEPACK_ADMIN_PASSWORD")

    Organization.transaction do
      organization = Organization.create!(name: name)
      user = User.create!(name: "Administrador", email: email, password: password)
      Membership.create!(organization: organization, user: user, role: :administrator)
      puts "Empresa #{organization.id} cadastrada."
    end
  end
end
