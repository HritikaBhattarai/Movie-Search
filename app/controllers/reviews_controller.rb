
class ReviewsController < ApplicationController

  before_action :authenticate_user! # Checks whether the user is logged in before accessing the controller actions

  def create # Creates a new review for a movie
    @review = current_user.reviews.new(review_params) # Creates a new review associated with the currently logged-in user using the permitted parameters

    if @review.save # Checks whether the review is valid and saves it in PostgreSQL
      redirect_to movie_path(@review.tmdb_id), notice: "Review submitted!" # Redirects to the movie details page with a success message
    else
      redirect_to movie_path(params[:review][:tmdb_id]), # Redirects to the same movie page if the review cannot be saved
                  alert: @review.errors.full_messages.to_sentence # Displays the validation errors as a readable message
    end
  end


  def destroy # Deletes an existing review
    @review = current_user.reviews.find(params[:id]) # Finds the review by ID, ensuring it belongs to the logged-in user

    tmdb_id = @review.tmdb_id # Stores the movie ID before deleting the review

    @review.destroy # Deletes the selected review from PostgreSQL

    redirect_to movie_path(tmdb_id), notice: "Review deleted!" # Redirects to the same movie page with a success message
  end


  private # Makes the following method accessible only within this controller

  def review_params # Defines which review parameters are allowed
    params.require(:review).permit(:tmdb_id, :rating, :content) # Allows only the movie ID, rating and review content to be submitted
  end

end
