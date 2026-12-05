// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { getNode } from '@formkit/core'
import { FormKit } from '@formkit/vue'
import { fireEvent } from '@testing-library/vue'
import { nextTick } from 'vue'

import { renderComponent } from '#tests/support/components/index.ts'
import { mockApplicationConfig } from '#tests/support/mock-applicationConfig.ts'
import { dataURItoBlob } from '#tests/support/utils.ts'
import { waitFor } from '#tests/support/vitest-wrapper.ts'

import { useNotifications } from '#shared/components/CommonNotifications/useNotifications.ts'

import { listenToFileDrags } from '#desktop/composables/dragAndDrop/__tests__/support/listenToFileDrags.ts'

const renderImageUploadInput = (
  props: Record<string, unknown> = {},
  options: Parameters<typeof renderComponent>[1] = {},
) => {
  return renderComponent(FormKit, {
    ...options,
    props: {
      id: 'imageUpload',
      type: 'imageUpload',
      name: 'imageUpload',
      label: 'Image Upload',
      formId: 'form',
      ...props,
    },
    form: true,
    router: true,
  })
}

describe('Fields - FieldImageUpload', () => {
  beforeEach(() => {
    mockApplicationConfig({
      'active_storage.content_types_allowed_inline': [
        'image/png',
        'image/jpeg',
        'image/jpg',
        'image/gif',
        'image/webp',
        'image/tiff',
      ],
    })
  })

  it('renders upload image file button', async () => {
    const view = renderImageUploadInput()

    const uploadImageButton = view.getByRole('button', { name: 'Upload image' })
    expect(uploadImageButton).toBeInTheDocument()

    const imageUploadInput = view.getByTestId('imageUploadInput')

    const clickSpy = vi.spyOn(imageUploadInput, 'click')

    await view.events.click(uploadImageButton)

    expect(
      clickSpy,
      'trigger click on button, which normally opens a window to choose file',
    ).toHaveBeenCalled()
  })

  it('renders placeholder value as image preview', async () => {
    const testValue = '/api/v1/system_assets/product_logo/1704708731'

    const view = renderImageUploadInput({
      placeholderImagePath: testValue,
    })

    const uploadImage = view.getByRole('img', { name: 'Image preview' })

    expect(uploadImage).toHaveAttribute('src', testValue)
  })

  it('does not allow to remove placeholder image', async () => {
    const view = renderImageUploadInput({
      placeholderImagePath: '/api/v1/system_assets/product_logo/1704708731',
    })

    expect(view.queryByRole('button', { name: 'Remove image' })).not.toBeInTheDocument()
  })

  it('supports removal of the uploaded image', async () => {
    const view = renderImageUploadInput({
      value: '/api/v1/system_assets/product_logo/1704708731',
    })

    const removeImageButton = view.getByRole('button', { name: 'Remove image' })

    await view.events.click(removeImageButton)

    expect(view.queryByRole('button', { name: 'Remove image' })).not.toBeInTheDocument()

    expect(getNode('imageUpload')?._value).toEqual('')
  })

  it('shows placeholder image after removing uploaded image', async () => {
    const placeholder = '/api/v1/system_assets/product_logo/placeholder'
    const value = '/api/v1/system_assets/product_logo/value'

    const view = renderImageUploadInput({
      placeholderImagePath: placeholder,
      value,
    })

    const uploadImage = view.getByRole('img', { name: 'Image preview' })

    expect(uploadImage).toHaveAttribute('src', value)

    const removeImageButton = view.getByRole('button', { name: 'Remove image' })

    await view.events.click(removeImageButton)

    expect(uploadImage).toHaveAttribute('src', placeholder)
  })

  it('offers the image formats allowed inline plus SVG', () => {
    const view = renderImageUploadInput()

    expect(view.getByTestId('imageUploadInput')).toHaveAttribute(
      'accept',
      'image/png,image/jpg,image/jpeg,image/gif,image/webp,image/svg+xml',
    )
  })

  describe('drop zone', () => {
    const testImage =
      'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVQYV2NgYAAAAAMAAWgmWQ0AAAAASUVORK5CYII='

    const imageFile = () => new File([dataURItoBlob(testImage)], 'logo.png', { type: 'image/png' })

    // jsdom has no `DataTransfer`.
    const fileDrag = {
      dataTransfer: { items: [{ kind: 'file', type: 'image/png' }], types: ['Files'] },
    }

    const fileDrop = (files: File[]) => ({
      dataTransfer: {
        files,
        items: files.map((file) => ({ kind: 'file', type: file.type })),
        types: ['Files'],
      },
    })

    const notificationMessages = () =>
      useNotifications().notifications.value.map(({ message, messagePlaceholder }) => ({
        message,
        messagePlaceholder,
      }))

    beforeEach(() => {
      useNotifications().clearAllNotifications()

      listenToFileDrags()
    })

    // The field listens only once its template ref is set, after the first render.
    const renderDropZone = async (props: Record<string, unknown> = {}) => {
      // The zone reports its end only once it has faded out.
      const view = renderImageUploadInput(props, { global: { stubs: { transition: false } } })
      await nextTick()

      return { view, field: view.getByTestId('imageUploadInput').parentElement! }
    }

    it('reveals itself while a file is dragged over the window', async () => {
      const { view } = await renderDropZone()

      expect(view.queryByTestId('dropZone')).not.toBeInTheDocument()

      await fireEvent.dragEnter(document.body, fileDrag)

      const dropZone = await view.findByTestId('dropZone')

      // eslint-disable-next-line no-restricted-syntax -- the revealed and active states differ only in colour
      expect(dropZone).toHaveClass('border-muted')
      expect(dropZone).toHaveTextContent('Drop image file here')
      // eslint-disable-next-line no-restricted-syntax -- the hidden content keeps its space, so only its class tells
      expect(view.getByRole('button', { name: 'Upload image' })).toHaveClass('invisible')
    })

    it('shows the active state while the file is over the field', async () => {
      const { view, field } = await renderDropZone()

      await fireEvent.dragEnter(field, fileDrag)

      // eslint-disable-next-line no-restricted-syntax -- the revealed and active states differ only in colour
      expect(await view.findByTestId('dropZone')).toHaveClass('border-blue-800')

      await fireEvent.dragLeave(field, { ...fileDrag, relatedTarget: document.body })

      // eslint-disable-next-line no-restricted-syntax -- the revealed and active states differ only in colour
      expect(view.getByTestId('dropZone')).toHaveClass('border-muted')
    })

    it('shows the active state also for a file it will reject', async () => {
      const { view, field } = await renderDropZone()

      await fireEvent.dragEnter(field, {
        dataTransfer: { items: [{ kind: 'file', type: 'application/pdf' }], types: ['Files'] },
      })

      // eslint-disable-next-line no-restricted-syntax -- the revealed and active states differ only in colour
      expect(await view.findByTestId('dropZone')).toHaveClass('border-blue-800')
    })

    it('hides again when the file leaves the window', async () => {
      const { view } = await renderDropZone()

      await fireEvent.dragEnter(document.body, fileDrag)
      expect(await view.findByTestId('dropZone')).toBeInTheDocument()

      await fireEvent.dragLeave(document.body, fileDrag)

      await waitFor(() => expect(view.queryByTestId('dropZone')).not.toBeInTheDocument())
      // eslint-disable-next-line no-restricted-syntax -- the hidden content keeps its space, so only its class tells
      expect(view.getByRole('button', { name: 'Upload image' })).not.toHaveClass('invisible')
    })

    it('takes and previews a dropped image', async () => {
      const { view, field } = await renderDropZone()

      await fireEvent.dragEnter(field, fileDrag)
      expect(await view.findByTestId('dropZone')).toBeInTheDocument()

      await fireEvent.drop(field, fileDrop([imageFile()]))

      await waitFor(() => expect(view.queryByTestId('dropZone')).not.toBeInTheDocument())
      await waitFor(() => {
        expect(getNode('imageUpload')?.value).toEqual(testImage)
        expect(view.getByRole('img', { name: 'Image preview' })).toHaveAttribute('src', testImage)
      })
      expect(notificationMessages()).toEqual([])
    })

    it('keeps the current image and says so when the file is not an image it takes', async () => {
      const value = '/api/v1/system_assets/product_logo/value'
      const { field } = await renderDropZone({ value })

      await fireEvent.drop(
        field,
        fileDrop([new File(['%PDF'], 'report.pdf', { type: 'application/pdf' })]),
      )

      expect(notificationMessages()).toEqual([
        {
          message: 'This file cannot be added. You can add images in these formats: %s.',
          messagePlaceholder: ['PNG, JPG, JPEG, GIF, WEBP, SVG'],
        },
      ])
      expect(getNode('imageUpload')?.value).toEqual(value)
    })

    it('keeps the current image and says so when several files are dropped', async () => {
      const value = '/api/v1/system_assets/product_logo/value'
      const { field } = await renderDropZone({ value })

      await fireEvent.drop(field, fileDrop([imageFile(), imageFile()]))

      expect(notificationMessages()).toEqual([
        { message: 'This field allows only one file.', messagePlaceholder: undefined },
      ])
      expect(getNode('imageUpload')?.value).toEqual(value)
    })

    it('stays hidden while the field is disabled', async () => {
      const { view } = await renderDropZone({ disabled: true })

      await fireEvent.dragEnter(document.body, fileDrag)
      await nextTick()

      expect(view.queryByTestId('dropZone')).not.toBeInTheDocument()
    })

    it('takes no drop while the field is disabled', async () => {
      const value = '/api/v1/system_assets/product_logo/value'
      const { field } = await renderDropZone({ disabled: true, value })
      const readSpy = vi.spyOn(FileReader.prototype, 'readAsDataURL')

      await fireEvent.drop(field, fileDrop([imageFile()]))

      expect(readSpy, 'dropped file never read').not.toHaveBeenCalled()
      expect(notificationMessages()).toEqual([])
      expect(getNode('imageUpload')?.value).toEqual(value)
    })

    it('takes no image of a drag that starts in the page, for which it stays hidden', async () => {
      const value = '/api/v1/system_assets/product_logo/value'
      const { view, field } = await renderDropZone({ value })
      const readSpy = vi.spyOn(FileReader.prototype, 'readAsDataURL')

      // Chrome reports an image dragged from the page as a file.
      await fireEvent.dragStart(document.body)
      await fireEvent.dragEnter(field, fileDrag)
      await nextTick()

      expect(view.queryByTestId('dropZone')).not.toBeInTheDocument()

      await fireEvent.drop(field, fileDrop([imageFile()]))

      expect(readSpy, 'dropped file never read').not.toHaveBeenCalled()
      expect(notificationMessages()).toEqual([])
      expect(getNode('imageUpload')?.value).toEqual(value)
    })
  })
})

// Cover all use cases from the FormKit custom input checklist.
//   More info here: https://formkit.com/essentials/custom-inputs#input-checklist
describe('Fields - FieldImageUpload - Input Checklist', () => {
  it('implements input id attribute', async () => {
    const view = renderImageUploadInput({
      id: 'test_id',
    })

    expect(view.getByLabelText('Image Upload')).toHaveAttribute('id', 'test_id')
  })

  it('implements input name', async () => {
    const view = renderImageUploadInput({
      name: 'test_name',
    })

    expect(view.getByLabelText('Image Upload')).toHaveAttribute('name', 'test_name')
  })

  it('implements blur handler', async () => {
    const blurHandler = vi.fn()

    const view = renderImageUploadInput({
      onBlur: blurHandler,
    })

    view.getByLabelText('Image Upload').focus()

    await view.events.tab()

    expect(blurHandler).toHaveBeenCalledOnce()
  })

  it('implements input handler', async () => {
    const view = renderImageUploadInput()

    const imageUploadInput = view.getByTestId('imageUploadInput')

    const testValue =
      'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVQYV2NgYAAAAAMAAWgmWQ0AAAAASUVORK5CYII='

    const testFile = new File([dataURItoBlob(testValue)], 'foo.png', {
      type: 'image/png',
    })

    await view.events.upload(imageUploadInput, testFile)

    await waitFor(() => {
      expect(getNode('imageUpload')?.value).toEqual(testValue)

      const uploadImage = view.getByRole('img', { name: 'Image preview' })

      expect(uploadImage).toHaveAttribute('src', testValue)
    })
  })

  it('implements input value display', async () => {
    const testValue = '/api/v1/system_assets/product_logo/1704708731'

    const view = renderImageUploadInput({
      value: testValue,
    })

    const uploadImage = view.getByRole('img', { name: 'Image preview' })

    expect(uploadImage).toHaveAttribute('src', testValue)
  })

  it('implements disabled', async () => {
    const view = renderImageUploadInput({
      disabled: true,
    })

    expect(view.getByLabelText('Image Upload')).toBeDisabled()

    const clickEvent = vi.fn()
    HTMLInputElement.prototype.click = clickEvent

    const uploadImageButton = view.getByRole('button', { name: 'Upload image' })

    expect(uploadImageButton).toBeDisabled()

    await view.events.click(uploadImageButton)

    expect(clickEvent).not.toHaveBeenCalled()
  })

  it('implements attribute passthrough', async () => {
    const view = renderImageUploadInput({
      'test-attribute': 'test_value',
    })

    expect(view.getByLabelText('Image Upload')).toHaveAttribute('test-attribute', 'test_value')
  })

  it('implements standardized classes', async () => {
    const view = renderImageUploadInput()

    expect(view.getByLabelText('Image Upload')).toHaveClass('formkit-input')
  })
})
