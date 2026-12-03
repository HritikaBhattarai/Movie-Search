class CreateMovieSearches < ActiveRecord::Migration[8.1]
  def change
    create_table :movie_searches do |t|
      t.string :query, null: false
      t.jsonb :movie_ids, null: false, default: []

      t.timestamps
    end
add_index :movie_searches, :query, unique: true
  end
end
