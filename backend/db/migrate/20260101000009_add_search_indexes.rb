# Trigram indexes make `ILIKE '%term%'` use an index instead of scanning,
# and give similarity() for ranking global search results.
class AddSearchIndexes < ActiveRecord::Migration[8.1]
  def change
    enable_extension "pg_trgm"
    add_index :experiments, :title, using: :gin, opclass: :gin_trgm_ops, name: "index_experiments_on_title_trgm"
    add_index :subjects, :name, using: :gin, opclass: :gin_trgm_ops, name: "index_subjects_on_name_trgm"
    add_index :parts, :name, using: :gin, opclass: :gin_trgm_ops, name: "index_parts_on_name_trgm"
  end
end
