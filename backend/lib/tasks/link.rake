namespace :link do
  desc "Import DANDI 001201 (LINK) bundles made by tools/link_import. DIR defaults to /data/link (mounted by infra/docker-compose.yml)"
  task :import, [:dir] => :environment do |_t, args|
    dir = args[:dir] || ENV.fetch("LINK_DIR", "/data/link")
    results = Datasets::LinkImporter.new(dir).call
    puts "Done: #{results.count(:imported)} imported, #{results.count(:skipped)} already present."
  end
end
