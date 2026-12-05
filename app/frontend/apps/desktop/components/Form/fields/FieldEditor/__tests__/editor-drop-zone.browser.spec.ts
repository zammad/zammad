// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { config } from '@vue/test-utils'
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest'
import { page, userEvent } from 'vitest/browser'

import {
  fileDataTransfer,
  findEditor,
  mountEditor,
  mountEditorWithAttachments,
} from '#shared/components/Form/fields/FieldEditor/__tests__/browser-utils.ts'

import { listenToFileDrags } from '#desktop/composables/dragAndDrop/__tests__/support/listenToFileDrags.ts'

const fileDrag = () => fileDataTransfer(new File(['notes'], 'notes.txt', { type: 'text/plain' }))

const dispatchDrag = (
  target: EventTarget,
  type: 'dragenter' | 'dragover' | 'dragleave' | 'drop',
  init: DragEventInit = {},
) => {
  const event = new DragEvent(type, {
    dataTransfer: fileDrag(),
    bubbles: true,
    cancelable: true,
    ...init,
  })

  target.dispatchEvent(event)

  return event
}

// The editor's own zone, next to the attachment field's on the same screen.
const editorContent = () =>
  page.getByRole('textbox').element().closest<HTMLElement>('[data-field="wrapper"]')!

const editorZone = () => editorContent().querySelector<HTMLElement>('[data-test-id="dropZone"]')

const allZones = () => document.querySelectorAll('[data-test-id="dropZone"]')

describe('Form - Field - Editor - drop zone', () => {
  beforeEach(listenToFileDrags)

  it('reveals itself while a file is dragged over the window and turns active over the editor', async () => {
    await mountEditor()
    const editor = await findEditor()

    expect(editorZone()).toBeNull()

    dispatchDrag(document.body, 'dragenter')

    await expect.poll(editorZone).not.toBeNull()
    // eslint-disable-next-line no-restricted-syntax -- the revealed and active states differ only in colour
    expect(editorZone()).toHaveClass('border-muted')

    dispatchDrag(editor.element(), 'dragenter')

    await expect.poll(() => editorZone()?.classList.contains('border-blue-800')).toBe(true)
    // eslint-disable-next-line no-restricted-syntax -- the editor zone has no fill, the text shows through
    expect(editorZone()).not.toHaveClass('bg-blue-600')

    dispatchDrag(editorContent(), 'dragleave', { relatedTarget: document.body })

    await expect.poll(() => editorZone()?.classList.contains('border-muted')).toBe(true)
  })

  describe('look', () => {
    // A stubbed transition wraps the zone in an element of its own, which it would take its corners
    //   from, and never ends, so the field would not learn that the zone is gone.
    const { transition } = config.global.stubs

    beforeAll(() => {
      config.global.stubs.transition = false
    })

    afterAll(() => {
      config.global.stubs.transition = transition
    })

    it('takes the place of the focus outline, square at the top under the toolbar', async () => {
      await mountEditor()
      const editor = await findEditor()

      await userEvent.click(editor)
      await userEvent.hover(editor)
      expect(getComputedStyle(editorContent()).outlineStyle).not.toBe('none')

      dispatchDrag(document.body, 'dragenter')
      await expect.poll(editorZone).not.toBeNull()

      await expect.poll(() => getComputedStyle(editorContent()).outlineStyle).toBe('none')

      const { borderTopLeftRadius, borderTopRightRadius, borderBottomLeftRadius } =
        getComputedStyle(editorZone()!)

      expect([borderTopLeftRadius, borderTopRightRadius]).toEqual(['0px', '0px'])
      expect(borderBottomLeftRadius).not.toBe('0px')

      window.dispatchEvent(new DragEvent('dragend'))

      // Back once the zone has faded out.
      await expect.poll(() => getComputedStyle(editorContent()).outlineStyle).not.toBe('none')
    })

    it('is round all round without a toolbar above it', async () => {
      await mountEditor({ extensionSet: 'reduced' })
      await findEditor()

      dispatchDrag(document.body, 'dragenter')
      await expect.poll(editorZone).not.toBeNull()

      const { borderTopLeftRadius, borderBottomLeftRadius } = getComputedStyle(editorZone()!)

      expect(borderTopLeftRadius).not.toBe('0px')
      expect(borderBottomLeftRadius).not.toBe('0px')
    })
  })

  it('hides itself once the file is dropped', async () => {
    await mountEditor()
    const editor = await findEditor()

    dispatchDrag(editor.element(), 'dragenter')
    await expect.poll(editorZone).not.toBeNull()

    dispatchDrag(editor.element(), 'drop')

    await expect.poll(editorZone).toBeNull()
  })

  it('hides itself once the file leaves the window', async () => {
    await mountEditor()
    await findEditor()

    dispatchDrag(document.body, 'dragenter')
    await expect.poll(editorZone).not.toBeNull()

    dispatchDrag(document.body, 'dragleave', { relatedTarget: null })

    await expect.poll(editorZone).toBeNull()
  })

  it('shows which zone is under the file next to the attachment field', async () => {
    await mountEditorWithAttachments()
    const editor = await findEditor()

    dispatchDrag(document.body, 'dragenter')
    await expect.poll(() => allZones().length).toBe(2)

    dispatchDrag(editor.element(), 'dragenter')

    await expect.poll(() => editorZone()?.classList.contains('border-blue-800')).toBe(true)

    const attachmentZone = Array.from(allZones()).find((zone) => zone !== editorZone())

    // eslint-disable-next-line no-restricted-syntax -- the revealed and active states differ only in colour
    expect(attachmentZone).toHaveClass('border-muted')
    // eslint-disable-next-line no-restricted-syntax -- the revealed and active states differ only in colour
    expect(attachmentZone).not.toHaveClass('border-blue-800')
  })

  it.each([
    ['the basic set', { extensionSet: 'basic' }],
    ['plain text', { contentType: 'text/plain' }],
    ['a disabled editor', { disabled: true }],
  ])('is no drop zone for %s', async (_, props) => {
    await mountEditor(props)
    await expect.element(page.getByRole('textbox')).toBeInTheDocument()

    dispatchDrag(document.body, 'dragenter')
    dispatchDrag(page.getByRole('textbox').element(), 'dragenter')

    await new Promise((resolve) => requestAnimationFrame(resolve))

    expect(allZones()).toHaveLength(0)
  })

  // A drop effect of `none` refuses the drop, a move of content inside the editor included.
  const recordDropEffects = (dataTransfer: DataTransfer) => {
    const written: string[] = []

    Object.defineProperty(dataTransfer, 'dropEffect', {
      get: () => written.at(-1) ?? 'none',
      set: (value: string) => {
        written.push(value)
      },
    })

    return written
  }

  it('leaves content dragged inside the editor to the editor', async () => {
    await mountEditor({ value: '<p>first</p>' })
    const editor = await findEditor()

    const dataTransfer = new DataTransfer()
    dataTransfer.setData('text/html', '<p>first</p>')
    const dropEffects = recordDropEffects(dataTransfer)

    const event = dispatchDrag(editor.element(), 'dragover', { dataTransfer })

    expect(event.defaultPrevented).toBe(true)
    expect(dropEffects).not.toContain('none')
    expect(allZones()).toHaveLength(0)
  })

  it('lets the editor take a dragged file', async () => {
    await mountEditor()
    const editor = await findEditor()

    const dataTransfer = fileDrag()
    const dropEffects = recordDropEffects(dataTransfer)

    const event = dispatchDrag(editor.element(), 'dragover', { dataTransfer })

    expect(event.defaultPrevented).toBe(true)
    expect(dropEffects).not.toContain('none')
  })
})
