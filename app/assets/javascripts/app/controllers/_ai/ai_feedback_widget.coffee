class App.AIFeedbackWidget extends App.Controller
  runId: null
  hasProvidedFeedback: false
  regenerateCallback: null

  elements:
    '.js-aiFeedbackQuestion':       'question'
    '.js-aiFeedbackToolbar':        'toolbar'
    '.js-aiFeedbackButtons':        'buttons'
    '.js-aiFeedbackAcknowledgment': 'acknowledgment'
    '.js-aiFeedbackComment':        'comment'
    '.js-aiFeedbackAlert':          'alert'

  events:
    'click .js-aiPositiveReaction': 'submitPositiveReaction'
    'click .js-aiNegativeReaction': 'submitNegativeReaction'
    'click .js-aiRegenerate':       'regenerateResult'
    'click .js-aiCommentCancel':    'cancelComment'
    'click .js-aiCommentSubmit':    'submitComment'

  constructor: ->
    super

    @render()

  render: =>
    @html App.view('ai/ai_feedback_widget')(
      runId:               @runId
      hasRegenerate:       typeof @regenerateCallback is 'function'
      hasProvidedFeedback: @hasProvidedFeedback
    )

  recordUsage: (payload = {}, successCallback = null, errorCallback = null) =>
    return if not @runId

    @alert.addClass('hide')
    payload.ai_analytics_run_id = @runId

    @ajax(
      # One request per run, so the feedback on another run shown beside it does not cancel this one.
      id:          "ai_analytics_usage_update_#{@runId}"
      type:        'PUT'
      url:         "#{@apiPath}/ai/analytics/usages"
      data:        JSON.stringify(payload)
      processData: true
      success:     successCallback
      error:       (data, status) =>
        details = data.responseJSON || {}

        showFeedbackAlert = errorCallback?(data, status)
        return if showFeedbackAlert is false

        @alert
          .html(details.error_human || details.error || __('Your feedback could not be recorded, please try again later.'))
          .removeClass('hide')
    )

  submitPositiveReaction: (e) ->
    @preventDefault(e)

    @recordUsage(rating: true, null, (data) =>
      return false if @feedbackAlreadyProvided(data)

      @hideAcknowledgment()
      @showQuestionAndButtons()
    )

    @hideQuestionAndButtons()
    @showAcknowledgment()

  submitNegativeReaction: (e) ->
    @preventDefault(e)

    @recordUsage(rating: false, null, (data) =>
      @hideComment()
      @showToolbar()

      if @feedbackAlreadyProvided(data)
        @showAcknowledgment()
        return false

      @showQuestionAndButtons()
    )

    @hideQuestionAndButtons()
    @hideToolbar()
    @showComment()

  regenerateResult: (e) ->
    @preventDefault(e)

    @regenerateCallback?(@runId)

  cancelComment: (e) ->
    @preventDefault(e)

    @hideComment()
    @showToolbar()
    @showAcknowledgment()

  submitComment: (e) ->
    @preventDefault(e)

    if commentText = @comment.find('textarea').val()
      @recordUsage(comment: commentText, @clearComment, (data) =>
        if @feedbackAlreadyProvided(data)
          @clearComment()
          return false

        @hideAcknowledgment()
        @hideToolbar()
        @showComment()
      )

    # The text stays until the request is answered, so a surrounding form still asks about a comment not stored yet.
    @comment.addClass('hide')
    @showToolbar()
    @showAcknowledgment()

  # Feedback may have been given meanwhile in another view of the same result.
  feedbackAlreadyProvided: (data) ->
    !!data.responseJSON?.feedback_already_provided

  showQuestionAndButtons: ->
    @question.removeClass('hide')
    @buttons.removeClass('hide')

  hideQuestionAndButtons: ->
    @question.addClass('hide')
    @buttons.addClass('hide')

  showToolbar: ->
    @toolbar.removeClass('hide')

  hideToolbar: ->
    @toolbar.addClass('hide')

  showAcknowledgment: ->
    @acknowledgment.removeClass('hide')

  hideAcknowledgment: ->
    @acknowledgment.addClass('hide')

  showComment: ->
    @comment.removeClass('hide')
    return if @comment.visible()

    @comment
      .ScrollTo()
      .find('textarea')
      .focus()

  hideComment: ->
    @comment.addClass('hide')
    @clearComment()

  # Emptied, so a surrounding form does not take a finished comment for an unsaved change.
  clearComment: =>
    @comment.find('textarea').val('')
