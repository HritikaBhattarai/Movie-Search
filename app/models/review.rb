class Review < ApplicationRecord
  belongs_to :user

  validates :tmdb_id, presence: true
  validates :rating, inclusion: { in: 1..5 }
  validates :content, presence: true
end