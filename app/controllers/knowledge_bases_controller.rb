# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class KnowledgeBasesController < KnowledgeBase::BaseController
  include KnowledgeBaseHelper

  def init
    render json: assets(params[:answer_translation_content_ids])
  end

  def visible_ids
    render json: calculate_visible_ids
  end

  def preview
    token = Token.renew_token! 'KnowledgeBasePreview'

    path = case params[:object]
           when 'KnowledgeBase'
             help_root_path params[:locale], preview_token: token
           when 'KnowledgeBaseCategory'
             help_category_path params[:locale], params[:id], preview_token: token
           when 'KnowledgeBaseAnswer'
             category_id = KnowledgeBase::Answer.find(params.expect(:id)).category_id
             help_answer_path params[:locale], category_id, params[:id], preview_token: token
           end

    redirect_to custom_path(path, KnowledgeBase.first, full: true), allow_other_host: true
  end

  private

  # A deactivated knowledge base has nothing to hand out, to nobody — an editor included. There is
  #   only ever one, so with it switched off the agent app is preloaded with no knowledge base at
  #   all rather than an empty one. See https://github.com/zammad/zammad/issues/6338
  def assets(answer_translation_content_ids = nil)
    return {} if !KnowledgeBase.active.exists?

    case KnowledgeBase.access_for_user(current_user)
    when :granular
      granular_assets(answer_translation_content_ids)
    when :editor
      editor_assets(answer_translation_content_ids)
    when :reader
      reader_assets(answer_translation_content_ids)
    else
      public_assets
    end
  end

  # Same gate as #assets, for the same reason.
  def calculate_visible_ids
    return {} if !KnowledgeBase.active.exists?

    case KnowledgeBase.access_for_user(current_user)
    when :granular
      KnowledgeBase::InternalAssets.new(current_user).visible_ids
    when :editor
      editor_assets_visible_ids
    when :reader
      reader_assets_visible_ids
    else
      {}
    end
  end

  def granular_assets(answer_translation_content_ids)
    KnowledgeBase::InternalAssets
      .new(current_user, answer_translation_content_ids: answer_translation_content_ids)
      .collect_assets
  end

  def editor_assets(answer_translation_content_ids)
    assets = [
      KnowledgeBase,
      KnowledgeBase::Translation,
      KnowledgeBase::Locale,
      KnowledgeBase::Category,
      KnowledgeBase::Category::Translation,
      KnowledgeBase::Answer,
      KnowledgeBase::Answer::Translation
    ].each_with_object({}) do |klass, memo|
      klass.find_in_batches do |group|
        memo = ApplicationModel::CanAssets.reduce(group, memo, :essential)
      end
    end

    if answer_translation_content_ids.present?
      contents = KnowledgeBase::Answer::Translation::Content.where(id: answer_translation_content_ids)
      assets = ApplicationModel::CanAssets.reduce(contents, assets)
    end

    assets
  end

  def editor_assets_visible_ids
    {
      answer_ids:   KnowledgeBase::Answer.pluck(:id),
      category_ids: KnowledgeBase::Category.pluck(:id)
    }
  end

  def reader_assets(answer_translation_content_ids)
    assets = [
      KnowledgeBase,
      KnowledgeBase::Translation,
      KnowledgeBase::Locale,
      KnowledgeBase::Category,
      KnowledgeBase::Category::Translation
    ].each_with_object({}) do |klass, memo|
      klass.find_in_batches do |group|
        memo = ApplicationModel::CanAssets.reduce(group, memo, :essential)
      end
    end

    KnowledgeBase::Answer.internal.find_in_batches do |group|
      assets = ApplicationModel::CanAssets.reduce group, assets, :essential
      translations = KnowledgeBase::Answer::Translation.where(answer_id: group.pluck(:id))
      assets = ApplicationModel::CanAssets.reduce(translations, assets, :essential)

      if answer_translation_content_ids.present?
        contents = KnowledgeBase::Answer::Translation::Content
          .joins(:translation)
          .where(
            id:                                 answer_translation_content_ids,
            knowledge_base_answer_translations: { answer_id: group }
          )

        assets = ApplicationModel::CanAssets.reduce(contents, assets)
      end
    end

    assets
  end

  def reader_assets_visible_ids
    {
      answer_ids:   KnowledgeBase::Answer.internal.pluck(:id),
      category_ids: KnowledgeBase::Category.pluck(:id)
    }
  end

  # assets for users who don't have KB permissions
  def public_assets
    return {} if !Setting.get('kb_active_publicly')

    ApplicationModel::CanAssets.reduce(KnowledgeBase.active, {}, :public)
  end
end
