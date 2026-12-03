class MovieSearch < ApplicationRecord
  validates :query, presence: true, uniqueness: true
end