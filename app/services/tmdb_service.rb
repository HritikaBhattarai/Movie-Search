
require "uri"
require "net/http"
require "json"
require "openssl"
require "timeout"

class TmdbService
  class ConnectionError < StandardError; end

  BASE_URL = "https://api.themoviedb.org/3"

  def initialize
    @token = nil
    @api_key = Rails.application.credentials.dig(:tmdb, :api_key)
  end
  # executes automatically whenever you create a new service object.

  # to fetch popular movies from tmdb 
  def popular_movies
    get("/movie/popular").fetch("results", []) # fetch retrieves the results in array format
  end

  # to search movies from the users keyword.
  def search_movies(query) # the users search term is placed in query and then request is sent to tmdb
    get("/search/movie", query: query).fetch("results", []) # fetch result extract the similar movies
  end

  # to fetch each individual movie details i.e. when user click specific tmdb id then this method return complete details of that id 
  def movie_details(id)
    get("/movie/#{id}")
  end

  # to save movie information in PostgreSQL i.e.to store data in postgre by checking postgre for any movie
  #find_or_initialize_by this helps to retrieve the record of any existing movie but doesnt create a new record.
  # find
  def save_movie(tmdb_movie)
    movie = Movie.find_or_initialize_by(tmdb_id: tmdb_movie["id"])

    # the assign is used to take info from tmdb and give to postgremovie model
    movie.assign_attributes(
      title: tmdb_movie["title"],
      overview: tmdb_movie["overview"],
      poster_path: tmdb_movie["poster_path"],
      backdrop_path: tmdb_movie["backdrop_path"],
      release_date: tmdb_movie["release_date"].presence,# presence is used as when if some movies doent have relesae date then it retuns nothing
      vote_average: tmdb_movie["vote_average"],
      vote_count: tmdb_movie["vote_count"],
      popularity: tmdb_movie["popularity"],
      raw_data: tmdb_movie
    )

    movie.save! # saves record to sql
    movie # returns the saved on
  end

  # checks postgre before fetching search results as it prevents unnecessary api req when a search ahs already been carried out
  def find_or_fetch_movies(query)
    normalized_query = query.to_s.strip.downcase.squish

    cached_search = MovieSearch.find_by(query: normalized_query)
# the system searches the movie first in the postgre table i.e. if the user has already searched abc movie before then after some time user again searches
# then the application finds the existing search record by going through the table

    if cached_search
      movie_records = Movie.where(tmdb_id: cached_search.movie_ids) # retrieves the movies from postgresql
                           .index_by { |movie| movie.tmdb_id.to_s }# to convert the retrieved records into a hash indexed by tmdb id 
#i.e. we do this so we ccan retrieve the movies quickly usimg the corresponding id
                      

      cached_movies = cached_search.movie_ids.filter_map do |id|# goes through movie id and removes null results.
        movie_records[id.to_s]&.raw_data # helps to find the corresponding movie record.
      end

      return cached_movies if cached_movies.length == cached_search.movie_ids.length
    #it checks whether every movie id is stored in the search cache and has a corresponding movie record with the useable data
    end

    # Fetch from TMDB if results are not cached or stored i.e. if the search doesnt exist in postgre or any movie records are missing, 
    #the application searches the tmdb and from here the earlier search_movies method gets called 
    results = search_movies(normalized_query)

    # this will return the saved movies
    movies = results.map do |tmdb_movie| #map goes through the results
      save_movie(tmdb_movie)#save_movie saves or update the movie in postgre which are collected in array 
    end

    # Update or create cached search for eg if someone searches abc, the applicatuon retrieve the saved results without connecting tmdb
    # with means that the cached movie recoreds are all available.
    search = cached_search || MovieSearch.new(query: normalized_query)
    search.movie_ids = movies.map(&:tmdb_id)
    search.save!

    results
  end

  private # the private method is used to communicate with tmdb

  # Send requests to TMDB
  def get(endpoint, params = {})
    uri = URI("#{BASE_URL}#{endpoint}") # uri is used to contruct the url
    request_params = params.dup # the params dup create a copy of the param which are passed to this method

    if @api_key.present?# this is used to add api key to the request
      request_params[:api_key] = @api_key
    else
      raise ConnectionError, "TMDB API key is missing from Rails credentials"
    end

    # Add query parameters BEFORE creating the request
    uri.query = URI.encode_www_form(request_params) if request_params.present?
    # this uri query converts parameters into url query format i.e.?query=Inception&api_key=YOUR_KEY

    #the 1st req tells tmdb to retrieve info with http get req and gives 2nd req to provide it in json format
    request = Net::HTTP::Get.new(uri)
    request["accept"] = "application/json"

    #to estavlish https connection and send the req and timeout is used to prevent the application
    #from waiting longer amt of time
    response = Net::HTTP.start(
      uri.hostname,
      uri.port,
      use_ssl: true,
      open_timeout: 5,
      read_timeout: 5
    ) do |http|
      http.request(request)
    end

    #here if tmdb returns unsuccessful http status, then an error is to be raised
    unless response.is_a?(Net::HTTPSuccess)
      raise ConnectionError, "TMDB returned status #{response.code}: #{response.body}"
    end

    JSON.parse(response.body)# tmdb returns json text and then it converts into ruby hashes and arrays for application to work

    #the errors are converted into the custom connectionerror
  rescue SocketError, SystemCallError,
         Net::OpenTimeout, Net::ReadTimeout,
         Net::WriteTimeout, OpenSSL::SSL::SSLError,
         Timeout::Error => e

    raise ConnectionError, e.message

    #to handle invalid json
  rescue JSON::ParserError => e
    raise ConnectionError, "Invalid TMDB response: #{e.message}"
  end
end
