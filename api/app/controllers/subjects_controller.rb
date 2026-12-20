class SubjectsController < ApplicationController
  def index
    subjects = Subject.order(:name)
    render json: subjects.map { |s| serialize(s) }
  end

  def show
    render json: serialize(Subject.find(params[:id]))
  end

  def create
    subject = Subject.create!(params.require(:subject).permit(:name, :species, :implanted_on))
    render json: serialize(subject), status: :created
  end

  private

  def serialize(s) = s.slice(:id, :name, :species, :implanted_on)
end
