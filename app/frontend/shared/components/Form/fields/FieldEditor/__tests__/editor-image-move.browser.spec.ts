// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { beforeEach, describe, expect, it, onTestFinished } from 'vitest'
import { userEvent } from 'vitest/browser'

import {
  addFileToImageDrops,
  createImageFile,
  dragToFieldEdge,
  EDITOR_IMAGE,
  editorElements,
  mountImage,
  selectImage,
} from './browser-utils.ts'

const imageInParagraph = (index: number) =>
  editorElements('p')[index]?.querySelector<HTMLImageElement>(EDITOR_IMAGE) ?? null

const imageFile = createImageFile()

const dragImageToSecondParagraph = async (image: HTMLImageElement) => {
  const target = editorElements('p')[1]

  await userEvent.dragAndDrop(image, target, {
    targetPosition: { x: target.clientWidth - 2, y: target.clientHeight / 2 },
  })

  await expect.poll(() => imageInParagraph(1)).toBeTruthy()
}

const dragImageOutsideOfEditor = async (image: HTMLImageElement) => {
  const dropZone = document.createElement('div')
  dropZone.style.height = '100px'
  dropZone.addEventListener('dragover', (event) => event.preventDefault())
  dropZone.addEventListener('drop', (event) => event.preventDefault())
  document.body.append(dropZone)
  onTestFinished(() => dropZone.remove())

  await userEvent.dragAndDrop(image, dropZone)
}

const dropOnSecondParagraph = (dataTransfer: DataTransfer) => {
  const target = editorElements('p')[1]
  const { right, top, height } = target.getBoundingClientRect()

  target.dispatchEvent(
    new DragEvent('drop', {
      bubbles: true,
      cancelable: true,
      clientX: right - 2,
      clientY: top + height / 2,
      dataTransfer,
    }),
  )
}

describe('moving image within editor', () => {
  beforeEach(() => addFileToImageDrops(imageFile))

  it('moves the image to where it is dropped instead of copying it', async () => {
    const { image } = await mountImage({ width: 200, following: '<p>Target paragraph</p>' })
    const { src } = image

    await dragImageToSecondParagraph(image)

    expect(editorElements(EDITOR_IMAGE)).toHaveLength(1)
    expect(editorElements('p')).toHaveLength(2)
    expect(imageInParagraph(0)).toBeNull()
    expect(imageInParagraph(1)!.src).toBe(src)
  })

  it('moves the image while it is framed for resizing', async () => {
    const { image } = await mountImage({ width: 200, following: '<p>Target paragraph</p>' })
    const { src } = image

    const frame = await selectImage()

    await dragImageToSecondParagraph(frame.querySelector('img')!)

    expect(editorElements(EDITOR_IMAGE)).toHaveLength(1)
    expect(imageInParagraph(0)).toBeNull()
    expect(imageInParagraph(1)!.src).toBe(src)
  })

  it('moves the image when dropped between the edge of the field and the text', async () => {
    const { image } = await mountImage({ width: 200, following: '<p>Target paragraph</p>' })

    await dragToFieldEdge(image, editorElements('p')[1])

    await expect.poll(() => imageInParagraph(1)).toBeTruthy()
    expect(editorElements(EDITOR_IMAGE)).toHaveLength(1)
    expect(imageInParagraph(0)).toBeNull()
  })

  // Control is the copy modifier on Linux, where the test browser runs.
  it('copies the image when dropped with the copy modifier held', async () => {
    const { image } = await mountImage({ width: 200, following: '<p>Target paragraph</p>' })
    const { src } = image

    await userEvent.keyboard('{Control>}')
    await dragImageToSecondParagraph(image)
    await userEvent.keyboard('{/Control}')

    expect(editorElements(EDITOR_IMAGE)).toHaveLength(2)
    expect(imageInParagraph(0)!.src).toBe(src)
    expect(imageInParagraph(1)!.src).toBe(src)
  })

  it('does not move an image dragged outside of the editor before on a later file drop', async () => {
    const { image } = await mountImage({ width: 200, following: '<p>Target paragraph</p>' })

    await dragImageOutsideOfEditor(image)

    const dataTransfer = new DataTransfer()
    dataTransfer.items.add(imageFile)
    dropOnSecondParagraph(dataTransfer)

    expect(imageInParagraph(0)).toBeTruthy()
    expect(imageInParagraph(1)).toBeNull()
  })

  it('inserts a later HTML drop instead of moving an image dragged outside of the editor before', async () => {
    const { image } = await mountImage({ width: 200, following: '<p>Target paragraph</p>' })

    await dragImageOutsideOfEditor(image)

    // ProseMirror releases a finished drag only after 50 ms.
    await new Promise((resolve) => setTimeout(resolve, 100))

    const dataTransfer = new DataTransfer()
    dataTransfer.setData('text/html', '<span>Dropped text</span>')
    dataTransfer.setData('text/plain', 'Dropped text')
    dropOnSecondParagraph(dataTransfer)

    await expect.poll(() => editorElements('p')[1].textContent).toContain('Dropped text')
    expect(imageInParagraph(0)).toBeTruthy()
    expect(imageInParagraph(1)).toBeNull()
  })
})
