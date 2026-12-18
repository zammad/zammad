// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { Slice } from '@tiptap/pm/model'
import { config } from '@vue/test-utils'
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest'
import { page, userEvent } from 'vitest/browser'

import {
  fileDataTransfer,
  findEditor,
  mountEditor as mountEditorWithOptions,
  mountEditorWithAttachments as mountEditorWithAttachmentsAndOptions,
  tiptapEditor,
} from '#shared/components/Form/fields/FieldEditor/__tests__/browser-utils.ts'
import { dataURLToBlob } from '#shared/utils/files.ts'
import { waitForAnimationFrame } from '#shared/utils/helpers.ts'

import { listenToFileDrags } from '#desktop/composables/dragAndDrop/__tests__/support/listenToFileDrags.ts'

// Dropped image files are only taken in when the system shows their type inline.
const mountOptions = {
  config: { 'active_storage.content_types_allowed_inline': ['image/png', 'image/jpeg'] },
}

const mountEditor = (props?: Record<string, unknown>) => mountEditorWithOptions(props, mountOptions)

const mountEditorWithAttachments = () => mountEditorWithAttachmentsAndOptions({}, mountOptions)

const PNG_DATA_URL =
  'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg=='

const imageFile = () => new File([dataURLToBlob(PNG_DATA_URL)], 'pixel.png', { type: 'image/png' })

const textFile = () => new File(['notes'], 'notes.txt', { type: 'text/plain' })

const fileDrag = () => fileDataTransfer(imageFile())

const textFileDrag = () => fileDataTransfer(textFile())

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

    it('shows no outline of its own all through the drag of a file it cannot insert', async () => {
      await mountEditor()
      const editor = await findEditor()

      await userEvent.click(editor)
      await userEvent.hover(editor)
      expect(getComputedStyle(editorContent()).outlineStyle).not.toBe('none')

      dispatchDrag(document.body, 'dragenter', { dataTransfer: textFileDrag() })

      await expect.poll(() => getComputedStyle(editorContent()).outlineStyle).toBe('none')
      expect(editorZone()).toBeNull()

      dispatchDrag(editor.element(), 'dragenter', { dataTransfer: textFileDrag() })
      dispatchDrag(editorContent(), 'dragleave', {
        dataTransfer: textFileDrag(),
        relatedTarget: document.body,
      })
      await waitForAnimationFrame()

      expect(getComputedStyle(editorContent()).outlineStyle).toBe('none')

      window.dispatchEvent(new DragEvent('dragend'))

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

  it('turns active for a drag with an image among other files', async () => {
    await mountEditor()
    const editor = await findEditor()

    const dataTransfer = () => fileDataTransfer(textFile(), imageFile())

    dispatchDrag(document.body, 'dragenter', { dataTransfer: dataTransfer() })
    await expect.poll(editorZone).not.toBeNull()

    dispatchDrag(editor.element(), 'dragenter', { dataTransfer: dataTransfer() })

    await expect.poll(() => editorZone()?.classList.contains('border-blue-800')).toBe(true)
  })

  it('leaves a file it cannot insert to the attachment field', async () => {
    await mountEditorWithAttachments()
    const editor = await findEditor()

    dispatchDrag(document.body, 'dragenter', { dataTransfer: textFileDrag() })
    await expect.poll(() => allZones().length).toBe(1)

    dispatchDrag(editor.element(), 'dragenter', { dataTransfer: textFileDrag() })
    await waitForAnimationFrame()

    expect(editorZone()).toBeNull()
    expect(allZones()).toHaveLength(1)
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

    await waitForAnimationFrame()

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

  const dropCursor = () =>
    document.querySelector<HTMLElement>(
      '.prosemirror-dropcursor-block, .prosemirror-dropcursor-inline',
    )

  const dragOverText = (dataTransfer: DataTransfer) => {
    const text = page.getByRole('textbox').element().querySelector('p')!
    const { left, top, height } = text.getBoundingClientRect()

    return dispatchDrag(text, 'dragover', {
      dataTransfer,
      clientX: left + 2,
      clientY: top + height / 2,
    })
  }

  it('shows where a dragged image lands', async () => {
    await mountEditor({ value: '<p>first</p>' })
    await findEditor()

    dragOverText(fileDrag())

    await expect.poll(dropCursor).not.toBeNull()
    expect(dropCursor()).toBeVisible()
  })

  it('refuses a file it cannot insert, without a place for it to land', async () => {
    await mountEditor({ value: '<p>first</p>' })
    await findEditor()

    const dataTransfer = textFileDrag()
    const dropEffects = recordDropEffects(dataTransfer)

    dragOverText(dataTransfer)

    expect(dropEffects).toEqual(['none'])

    await expect.poll(dropCursor).not.toBeNull()
    await expect.poll(() => dropCursor()?.checkVisibility()).toBe(false)
  })

  it('refuses a file it cannot insert as soon as it enters the text', async () => {
    await mountEditor({ value: '<p>first</p>' })
    const editor = await findEditor()

    const dataTransfer = textFileDrag()
    const dropEffects = recordDropEffects(dataTransfer)

    const event = dispatchDrag(editor.element().querySelector('p')!, 'dragenter', { dataTransfer })

    expect(event.defaultPrevented).toBe(true)
    expect(dropEffects).toEqual(['none'])
  })

  it('refuses a file it cannot insert after an editor drag that ended elsewhere', async () => {
    await mountEditor({ value: '<p>first</p>' })
    await findEditor()

    // ProseMirror only forgets its own drag on a drop or end that reaches the editor.
    tiptapEditor().view.dragging = { slice: Slice.empty, move: true }

    const dataTransfer = textFileDrag()
    const dropEffects = recordDropEffects(dataTransfer)

    dragOverText(dataTransfer)

    expect(dropEffects).toEqual(['none'])
  })

  it('shows where an image moved inside the editor lands, whatever its type', async () => {
    await mountEditor({ value: '<p>first</p>' })
    await findEditor()

    tiptapEditor().view.dragging = { slice: Slice.empty, move: true }

    const dataTransfer = fileDataTransfer(new File(['gif'], 'moved.gif', { type: 'image/gif' }))
    dataTransfer.setData('text/html', '<img src="moved.gif">')

    dragOverText(dataTransfer)

    await expect.poll(dropCursor).not.toBeNull()
    expect(dropCursor()).toBeVisible()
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
