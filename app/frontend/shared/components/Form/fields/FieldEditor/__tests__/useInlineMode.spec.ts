// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { defineComponent, ref, useTemplateRef, type Ref } from 'vue'

import renderComponent from '#tests/support/components/renderComponent.ts'

import type { FieldEditorProps } from '#shared/components/Form/fields/FieldEditor/types.ts'
import { useInlineMode } from '#shared/components/Form/fields/FieldEditor/useInlineMode.ts'
import type { FormFieldContext } from '#shared/components/Form/types/field.ts'
import { KeyboardKey } from '#shared/composables/useKeyboardEventBus/types.ts'
import { useKeyboardEventBus } from '#shared/composables/useKeyboardEventBus/useKeyboardEventBus.ts'

const renderInlineModeWrapper = (
  context: { inline: boolean; disabled?: boolean },
  overlayEscape?: { key: string; handler: () => void },
) => {
  const Component = defineComponent({
    setup() {
      // Stands for a flyout or dialog around the editor, which subscribes before the field.
      if (overlayEscape) useKeyboardEventBus(KeyboardKey.Escape, overlayEscape)

      const fieldContext = ref({
        id: 'editor-field',
        node: { emit: vi.fn() },
        reset: vi.fn(),
        ...context,
      }) as unknown as Ref<FormFieldContext<FieldEditorProps>>

      const { isEditing, onWrapperClick } = useInlineMode(fieldContext, useTemplateRef('wrapper'))

      return { isEditing, onWrapperClick }
    },
    template: `
      <div ref="wrapper" role="button" @click="onWrapperClick">{{ isEditing }}</div>
    `,
  })

  return renderComponent(Component)
}

describe('useInlineMode', () => {
  it('starts editing when an inline field is clicked', async () => {
    const wrapper = renderInlineModeWrapper({ inline: true })

    await wrapper.events.click(wrapper.getByRole('button'))

    expect(wrapper.getByRole('button')).toHaveTextContent('true')
  })

  // A disabled editor renders with pointer events on, so the content stays
  //   selectable (#6494) and the click reaches the wrapper again.
  it('does not start editing when the inline field is disabled', async () => {
    const wrapper = renderInlineModeWrapper({ inline: true, disabled: true })

    await wrapper.events.click(wrapper.getByRole('button'))

    expect(wrapper.getByRole('button')).toHaveTextContent('false')
  })

  it('does not start editing when the field is not in inline mode', async () => {
    const wrapper = renderInlineModeWrapper({ inline: false })

    await wrapper.events.click(wrapper.getByRole('button'))

    expect(wrapper.getByRole('button')).toHaveTextContent('false')
  })

  it('leaves Escape to the overlay around an editor that is not in inline mode', async () => {
    const overlayEscape = { key: 'overlay', handler: vi.fn() }
    const wrapper = renderInlineModeWrapper({ inline: false }, overlayEscape)

    await wrapper.events.keyboard('{Escape}')

    expect(overlayEscape.handler).toHaveBeenCalledTimes(1)

    wrapper.unmount()
  })

  it('takes Escape from the overlay only while an inline field is being edited', async () => {
    const overlayEscape = { key: 'overlay', handler: vi.fn() }
    const wrapper = renderInlineModeWrapper({ inline: true }, overlayEscape)

    await wrapper.events.keyboard('{Escape}')

    expect(overlayEscape.handler).toHaveBeenCalledTimes(1)

    await wrapper.events.click(wrapper.getByRole('button'))
    await wrapper.events.keyboard('{Escape}')

    expect(overlayEscape.handler).toHaveBeenCalledTimes(1)
    expect(wrapper.getByRole('button')).toHaveTextContent('false')

    await wrapper.events.keyboard('{Escape}')

    expect(overlayEscape.handler).toHaveBeenCalledTimes(2)

    wrapper.unmount()
  })
})
