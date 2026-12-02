// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { getNode } from '@formkit/core'
import { describe, expect, it, onTestFinished, vi } from 'vitest'
import { page, userEvent } from 'vitest/browser'

import { mountComponent } from '#tests/browser/utils.ts'

import {
  mockFormUploadCacheAddMutation,
  waitForFormUploadCacheAddMutationCalls,
} from '#shared/components/Form/fields/FieldFile/graphql/mutations/uploadCache/add.mocks.ts'
import Form from '#shared/components/Form/Form.vue'
import { getEditorComponents } from '#shared/components/Form/initializeFieldEditor.ts'
import { getNodeByName } from '#shared/components/Form/utils.ts'
import { convertToGraphQLId } from '#shared/graphql/utils.ts'

import {
  editorHtml,
  fileDataTransfer,
  findEditor,
  MOVE_TO_END,
  mountEditor,
  moveCursorToStart,
} from './browser-utils.ts'

const PNG_DATA_URL =
  'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg=='

// Dropped image files are only taken in when the system shows their type inline.
const config = { 'active_storage.content_types_allowed_inline': ['image/png', 'image/jpeg'] }

const ATTACHMENTS_FORM_ID = 'editor-drop-attachments'

const value = () => String(getNode('editor')?.value ?? '')

const imageFile = async () =>
  new File([await (await fetch(PNG_DATA_URL)).blob()], 'pixel.png', { type: 'image/png' })

const paragraph = (text: string) =>
  Array.from(page.getByRole('textbox').element().querySelectorAll('p')).find(
    (element) => element.textContent === text,
  )!

const dropAt = (clientX: number, clientY: number, files: File[]) =>
  page
    .getByRole('textbox')
    .element()
    .dispatchEvent(
      new DragEvent('drop', {
        dataTransfer: fileDataTransfer(...files),
        clientX,
        clientY,
        bubbles: true,
        cancelable: true,
      }),
    )

// At the start of the paragraph's text, where the drop cursor shows the files to land.
const dropOnStartOf = (text: string, ...files: File[]) => {
  const { left, top, height } = paragraph(text).getBoundingClientRect()

  dropAt(left + 1, top + height / 2, files)
}

// Between two characters of the paragraph's text.
const dropInside = (text: string, offset: number, ...files: File[]) => {
  const range = document.createRange()

  range.setStart(paragraph(text).firstChild!, offset)

  const { left, top, height } = range.getBoundingClientRect()

  dropAt(left, top + height / 2, files)
}

// Holds the dropped image back from the editor until it is let go, so text can be typed while it is
//   still being read, however fast the runner is.
const holdImageReading = () => {
  const { readAsDataURL } = FileReader.prototype
  const held: (() => void)[] = []
  let isLetGo = false

  vi.spyOn(FileReader.prototype, 'readAsDataURL').mockImplementation(function read(
    this: FileReader,
    blob: Blob,
  ) {
    const reading = () => readAsDataURL.call(this, blob)

    if (isLetGo) reading()
    else held.push(reading)
  })
  onTestFinished(() => {
    vi.restoreAllMocks()
  })

  return () => {
    isLetGo = true
    held.splice(0).forEach((reading) => reading())
  }
}

const mockUploads = () =>
  mockFormUploadCacheAddMutation((variables) => ({
    formUploadCacheAdd: {
      // The variable is typed as the GraphQL list input, which also accepts a single value.
      uploadedFiles: [variables.files].flat().map((file, index) => ({
        id: convertToGraphQLId('Store', index + 1),
        name: file.name,
        type: file.type,
        size: 0,
      })),
    },
  }))

const orderOf = (...parts: string[]) => parts.map((part) => value().indexOf(part))

describe('Form - Field - Editor - dropped files', () => {
  it('puts a dropped image where it was dropped, not at the cursor', async () => {
    mockUploads()

    await mountEditor({ formId: 'editor-drop', value: '<p>first</p><p>second</p>' }, { config })

    await userEvent.click(await findEditor())
    await userEvent.keyboard(MOVE_TO_END)

    dropOnStartOf('first', await imageFile())

    await expect.poll(value).toContain('<img')

    const [image, first, second] = orderOf('<img', 'first', 'second')

    expect(image).toBeLessThan(first)
    expect(first).toBeLessThan(second)
  })

  it('keeps the drop position while text is typed before it during the reading of the image', async () => {
    mockUploads()

    const letGo = holdImageReading()

    await mountEditor({ formId: 'editor-drop', value: '<p>first</p><p>second</p>' }, { config })

    await moveCursorToStart(await findEditor())

    dropInside('second', 3, await imageFile())

    await userEvent.keyboard('X')
    await expect.poll(value).toContain('Xfirst')

    letGo()

    await expect.poll(value).toContain('<img')
    expect(value()).toMatch(/sec<img [^>]*>/)
  })

  it('puts a dropped image of the reduced set where it was dropped', async () => {
    await mountEditor({ extensionSet: 'reduced', value: '<p>first</p><p>second</p>' }, { config })

    await userEvent.click(await findEditor())
    await userEvent.keyboard(MOVE_TO_END)

    dropOnStartOf('first', await imageFile())

    await expect.poll(value).toContain('<img')

    const [image, second] = orderOf('<img', 'second')

    expect(image).toBeLessThan(second)
  })

  it('hands any other dropped file to the attachments', async () => {
    mockUploads()

    await mountComponent(
      Form,
      {
        formId: ATTACHMENTS_FORM_ID,
        schema: [
          { name: 'editor', type: 'editor' },
          { name: 'attachments', type: 'file', props: { multiple: true } },
        ],
      },
      { config },
    )

    await userEvent.click(await findEditor())
    await userEvent.keyboard('first')
    await expect.poll(editorHtml).toContain('first')

    dropOnStartOf('first', new File(['notes'], 'notes.txt', { type: 'text/plain' }))

    const calls = await waitForFormUploadCacheAddMutationCalls()

    expect([calls.at(-1)?.variables.files].flat()).toEqual([
      expect.objectContaining({ name: 'notes.txt', type: 'text/plain' }),
    ])
    // Once uploaded, so no upload outlives the example.
    await expect
      .poll(() => getNodeByName(ATTACHMENTS_FORM_ID, 'attachments')?.value)
      .toEqual([expect.objectContaining({ name: 'notes.txt' })])
    expect(editorHtml()).not.toContain('notes')
  })

  it('has no drop zone in the mobile app', () => {
    expect(getEditorComponents().dropZone).toBeFalsy()
  })
})
