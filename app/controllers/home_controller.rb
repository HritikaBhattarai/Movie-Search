
class HomeController < ApplicationController

  before_action :authenticate_user! # Checks whether the user is logged in before accessing any action

  def index # Displays popular movies on the homepage
    service = TmdbService.new # Creates a new object of the TmdbService class
    @movies = service.popular_movies # Calls the popular_movies method to fetch popular movies from TMDB

    # Saves each popular movie in the PostgreSQL database
    @movies.each do |movie|
      service.save_movie(movie) # Saves or updates the movie in the database
    end

  rescue TmdbService::ConnectionError => e # Handles errors if the TMDB API connection fails
    Rails.logger.error("TMDB error: #{e.message}") # Prints the error message in the Rails log
    @movies = [] # Assigns an empty array if movies cannot be fetched
  end


  def search # Searches for movies based on the user's search input
    @query = params[:query].to_s.strip # Gets the search term from the URL and removes extra spaces
    service = TmdbService.new # Creates a new object of the TmdbService class

    @movies = if @query.present? # Checks whether the user has entered a search term
      service.find_or_fetch_movies(@query) # Gets movies from the database or fetches them from TMDB
    else
      [] # Returns an empty array if no search term is entered
    end

    render :index # Displays the search results using the homepage view

  rescue TmdbService::ConnectionError => e # Handles errors if the TMDB search request fails
    Rails.logger.error("TMDB search error: #{e.message}") # Prints the error message in the Rails log
    @movies = [] # Assigns an empty array if the search fails
    render :index # Displays the homepage with no search results
  end


  def show # Displays details and reviews of a selected movie
    service = TmdbService.new # Creates a new object of the TmdbService class

    # Checks whether the movie details are already stored in PostgreSQL
    cached_movie = Movie.find_by(tmdb_id: params[:id])

    if cached_movie&.raw_data.present? # Checks whether the movie and its saved data are available
      @movie = cached_movie.raw_data # Uses the movie data already stored in the database
    else
      # Fetches movie details from TMDB if data is not available in the database
      @movie = service.movie_details(params[:id])

      # Saves the fetched movie details in PostgreSQL
      service.save_movie(@movie)
    end

    # Fetches all reviews written for the selected movie
    @reviews = Review.where(tmdb_id: params[:id])
                     .includes(:user) # Also loads the users who wrote the reviews
                     .order(created_at: :desc) # Displays the newest reviews first

  rescue TmdbService::ConnectionError => e # Handles errors if the TMDB movie details request fails
    Rails.logger.error("TMDB movie details error: #{e.message}") # Prints the error message in the Rails log
    @movie = nil # Assigns nil if movie details cannot be fetched
    @reviews = [] # Assigns an empty array if reviews cannot be displayed
  end
end
