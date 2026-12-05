# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class JobsController < ApplicationController
  prepend_before_action :authenticate_and_authorize!

  def index
    model_index_render(Job, params)
  end

  def show
    model_show_render(Job, params)
  end

  def create
    model_create_render(Job, params)
  end

  def update
    model_update_render(Job, params)
  end

  def search
    model_search_render(Job, params)
  end

  def run
    job = Job.find(params.expect(:id))

    raise Exceptions::UnprocessableContent, __('This scheduler is already running.') if !job.runnable_on_demand?

    JobRunJob.perform_later(job.id)

    render json: {}, status: :accepted
  end

  def destroy
    model_destroy_render(Job, params)
  end

end
