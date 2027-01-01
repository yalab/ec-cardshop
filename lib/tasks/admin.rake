namespace :admin do
  desc "Create or reset an admin: ADMIN_EMAIL=... ADMIN_PASSWORD=... bin/rails admin:create"
  task create: :environment do
    admin = AdminUser.find_or_initialize_by(email_address: ENV.fetch("ADMIN_EMAIL").strip.downcase)
    admin.update!(password: ENV.fetch("ADMIN_PASSWORD"))
    puts "Admin ready: #{admin.email_address}"
  end
end
