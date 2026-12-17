// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import renderComponent from '#tests/support/components/renderComponent.ts'

import AiAgentPopoverWithTrigger from '#desktop/components/AiAgent/AiAgentPopoverWithTrigger.vue'

describe('AiAgentPopoverWithTrigger', () => {
  it('renders the popover with the correct trigger', () => {
    const wrapper = renderComponent(AiAgentPopoverWithTrigger)

    expect(wrapper.getByIconName('ai-agent')).toBeInTheDocument()

    expect(wrapper.getByLabelText('AI agent')).toBeInTheDocument()

    expect(wrapper.getByIconName('pencil')).toHaveAttribute('aria-label', 'User is editing')
  })

  it('spins the ring of the avatar while the AI agent is at work', () => {
    const wrapper = renderComponent(AiAgentPopoverWithTrigger)

    // eslint-disable-next-line no-restricted-syntax -- the spinning ring is a CSS animation, only its class tells
    expect(wrapper.getByLabelText('AI agent').closest('.isolate')).toHaveClass(
      'before:animate-spin',
    )
  })
})
