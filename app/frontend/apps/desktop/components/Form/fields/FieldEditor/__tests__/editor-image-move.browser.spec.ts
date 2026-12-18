// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { describe, expect, it } from 'vitest'

import {
  addFileToImageDrops,
  createImageFile,
  dragToFieldEdge,
  EDITOR_IMAGE,
  editorElements,
  mountImage,
} from '#shared/components/Form/fields/FieldEditor/__tests__/browser-utils.ts'

describe('Form - Field - Editor - moving an image', () => {
  it('moves the image when dropped between the edge of the field and the text', async () => {
    const { image } = await mountImage({ width: 200, following: '<p>Target paragraph</p>' })

    addFileToImageDrops(createImageFile(image.src))

    await dragToFieldEdge(image, editorElements('p')[1])

    await expect.poll(() => editorElements('p')[1].querySelector(EDITOR_IMAGE)).toBeTruthy()
    expect(editorElements(EDITOR_IMAGE)).toHaveLength(1)
  })
})
