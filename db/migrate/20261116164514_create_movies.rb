class CreateMovies < ActiveRecord::Migration[8.1]
  def change
    create_table :movies do |t|
      t.bigint :tmdb_id
      t.string :title
      t.text :overview
      t.string :poster_path
      t.string :backdrop_path
      t.date :release_date
      t.decimal :vote_average
      t.integer :vote_count
      t.decimal :popularity
      t.jsonb :raw_data
      t.index :tmdb_id, unique: true

      t.timestamps
    end
  end
end
