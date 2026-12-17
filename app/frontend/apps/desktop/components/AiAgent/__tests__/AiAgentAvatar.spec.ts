// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import renderComponent from '#tests/support/components/renderComponent.ts'

import AiAgentAvatar from '#desktop/components/AiAgent/AiAgentAvatar.vue'

const avatar = (wrapper: ReturnType<typeof renderComponent>) =>
  wrapper.getByLabelText('AI agent').closest('.isolate')

describe('AiAgentAvatar', () => {
  it('keeps its ring still', () => {
    const wrapper = renderComponent(AiAgentAvatar)

    // eslint-disable-next-line no-restricted-syntax -- the spinning ring is a CSS animation, only its class tells
    expect(avatar(wrapper)).not.toHaveClass('before:animate-spin')
  })

  it('spins its ring with animation', () => {
    const wrapper = renderComponent(AiAgentAvatar, { props: { withAnimation: true } })

    // eslint-disable-next-line no-restricted-syntax -- the spinning ring is a CSS animation, only its class tells
    expect(avatar(wrapper)).toHaveClass('before:animate-spin')
  })
})
