// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { createNode, getNode } from '@formkit/core'
import { FormKit } from '@formkit/vue'
import { createEvent, fireEvent } from '@testing-library/vue'
import { expect } from 'vitest'
import { nextTick } from 'vue'

import { renderComponent } from '#tests/support/components/index.ts'
import type { ExtendedRenderResult } from '#tests/support/components/index.ts'
import { mockApplicationConfig } from '#tests/support/mock-applicationConfig.ts'
import { mockGraphQLApi } from '#tests/support/mock-graphql-api.ts'
import { waitUntil } from '#tests/support/utils.ts'

import { useNotifications } from '#shared/components/CommonNotifications/useNotifications.ts'
import type { FormFieldContext } from '#shared/components/Form/types/field.ts'
import { useSharedVisualConfig } from '#shared/composables/useSharedVisualConfig.ts'
import type { FormUploadCacheAddMutation } from '#shared/graphql/types.ts'
import { createDeferred } from '#shared/utils/helpers.ts'

// The image viewer is app-specific, the mobile one is used here to assert the
//   generic preview behavior of the field.
// eslint-disable-next-line import/no-restricted-paths
import CommonImageViewer from '#mobile/components/CommonImageViewer/CommonImageViewer.vue'

import { FormUploadCacheAddDocument } from '../graphql/mutations/uploadCache/add.api.ts'
import { FormUploadCacheRemoveDocument } from '../graphql/mutations/uploadCache/remove.api.ts'

import type { FieldFileProps } from '../types.ts'

const renderFileInput = (props: Record<string, unknown> = {}) => {
  renderComponent(CommonImageViewer)
  return renderComponent(FormKit, {
    props: {
      id: 'file',
      type: 'file',
      name: 'file',
      label: 'File',
      formId: 'form',
      ...props,
    },
    form: true,
    confirmation: true,
    router: true,
  })
}

const uploadFiles = async (
  files: File[],
  props?: Partial<FormFieldContext<FieldFileProps>>,
  options?: {
    skipWait: boolean
  },
) => {
  const filesSrc = files.map((file) => `data:${file.type};base64,`)
  const mockAdd = mockGraphQLApi(FormUploadCacheAddDocument).willResolve({
    formUploadCacheAdd: {
      uploadedFiles: files.map((file, idx) => ({
        id: String(idx + 1),
        name: file.name,
        size: file.size,
        type: file.type,
      })),
    },
  })
  const view = renderFileInput({
    multiple: true,
    ...props,
  })
  const fileInput = view.getByTestId('fileInput')

  await view.events.upload(fileInput, files)
  if (!options?.skipWait) {
    await waitUntil(() => mockAdd.calls.resolve)
  }
  return {
    view,
    filesSrc,
    mockAdd,
  }
}

// jsdom has no `DataTransfer`. The event bubbles from the hidden input to the drop zone around it.
// The drop zone listens only once its template ref is set, after the first render.
const dropFiles = async (view: ExtendedRenderResult, files: File[]) => {
  await nextTick()

  return fireEvent.drop(view.getByTestId('fileInput'), {
    dataTransfer: {
      files,
      items: files.map((file) => ({ kind: 'file', type: file.type })),
      types: ['Files'],
    },
  })
}

const notificationMessages = () =>
  useNotifications().notifications.value.map(({ message, messagePlaceholder }) => ({
    message,
    messagePlaceholder,
  }))

const getImageInViewer = (view: ExtendedRenderResult) => {
  const viewer = view.getByTestId('imageViewer')
  return viewer.querySelector('img')!
}

describe('Fields - FieldFile', () => {
  beforeEach(() => {
    mockApplicationConfig({
      'active_storage.content_types_allowed_inline': [
        'image/webp',
        'image/avif',
        'image/png',
        'image/gif',
        'image/jpeg',
        'image/tiff',
        'image/bmp',
        'image/vnd.adobe.photoshop',
        'image/vnd.microsoft.icon',
        'image/jpg',
      ],
    })
  })

  it('renders interactive file input', async () => {
    const view = renderFileInput({ multiple: true })

    const fileButton = view.getByRole('button', { name: 'Attach files' })
    expect(fileButton).toBeInTheDocument()

    const fileInput = view.getByTestId('fileInput')

    const clickSpy = vi.spyOn(fileInput, 'click')

    await view.events.click(fileButton)

    expect(
      clickSpy,
      'trigger click on input, which normally opens a window to load files',
    ).toHaveBeenCalled()
  })

  it('renders loaded files', async () => {
    const file = new File([], 'foo.png', { type: 'image/png' })
    const { view, filesSrc } = await uploadFiles([file])

    expect(view.container, 'text on button changed').toHaveTextContent('Attach another file')

    const filePreview = view.getByRole('button', { name: 'Preview foo.png' })
    expect(filePreview).toBeInTheDocument()

    await view.events.click(filePreview)

    const previewImage = getImageInViewer(view)

    expect(previewImage, 'image is shown in preview').toHaveAttribute('src', filesSrc[0])
  })

  it('exposes files to Form', async () => {
    const file = new File([], 'foo.png', { type: 'image/png' })
    const { view } = await uploadFiles([file])

    const node = getNode('file')
    expect(node).toBeDefined()
    expect(node?._value).toEqual([expect.objectContaining({ name: 'foo.png', type: 'image/png' })])

    node?.input([
      {
        name: 'bar.png',
        type: 'image/png',
        id: '1',
        size: 300,
        content: 'https://localhost/bar.png',
      },
    ])

    const filePreview = await view.findByRole('button', {
      name: 'Preview bar.png',
    })
    expect(filePreview).toBeInTheDocument()
  })

  it('renders non-images', async (ctx) => {
    ctx.skipConsole = true

    const file = new File([], 'foo.txt', { type: 'text/plain' })
    const { view } = await uploadFiles([file])

    const filePreview = view.getByRole('link', { name: 'Download foo.txt' })
    expect(filePreview).toBeInTheDocument()

    await view.events.click(filePreview)

    const imageViewer = view.getByTestId('imageViewer')
    expect(imageViewer, "non-images don't trigger viewer").toBeEmptyDOMElement()
  })

  it('renders several images and non-images', async () => {
    const [image1, pdf, image2] = [
      new File(['image1'], 'image1.png', { type: 'image/png' }),
      new File(['pdf'], 'pdf.pdf', { type: 'application/pdf' }),
      new File(['image2'], 'image2.png', { type: 'image/png' }),
    ]
    const { view } = await uploadFiles([image1, pdf, image2])

    const base64 = (str: string) => Buffer.from(str, 'utf8').toString('base64')

    const [srcImage1, srcImage2] = [
      `data:image/png;base64,${base64('image1')}`,
      `data:image/png;base64,${base64('image2')}`,
    ]

    const elementImage1 = view.getByRole('button', {
      name: 'Preview image1.png',
    })
    const elementPdf = view.getByRole('link', { name: 'Download pdf.pdf' })
    const elementImage2 = view.getByRole('button', {
      name: 'Preview image2.png',
    })

    expect(elementPdf).toBeInTheDocument()
    expect(elementImage2).toBeInTheDocument()

    await view.events.click(elementImage1)

    expect(getImageInViewer(view)).toHaveAttribute('src', srcImage1)

    await view.events.click(view.getByRole('button', { name: 'next image button' }))

    expect(getImageInViewer(view), 'show next image').toHaveAttribute('src', srcImage2)
  })

  it('can delete file', async () => {
    const file = new File([], 'foo.png', { type: 'image/png' })
    const mockRemove = mockGraphQLApi(FormUploadCacheRemoveDocument).willResolve({
      formUploadCacheRemove: {
        success: true,
      },
    })
    const { view } = await uploadFiles([file])

    await view.events.click(view.getByLabelText('Remove foo.png'))

    const imageViewer = view.getByTestId('imageViewer')
    expect(imageViewer, "removing doesn't trigger viewer").toBeEmptyDOMElement()

    await view.events.click(view.getByText('Delete'))

    await waitUntil(() => mockRemove.calls.resolve)

    expect(mockRemove.spies.resolve).toHaveBeenCalledWith({
      formId: 'form',
      fileIds: ['1'],
    })

    expect(
      view.queryByRole('button', { name: 'foo.png' }),
      'file is removed',
    ).not.toBeInTheDocument()
  })

  test("can delete file that doesn't have an id", async () => {
    const file = new File([], 'foo.png', { type: 'image/png' })
    const mockRemove = mockGraphQLApi(FormUploadCacheRemoveDocument)
    const view = renderFileInput({
      multiple: true,
      value: [
        {
          name: file.name,
          size: file.size,
          type: file.type,
        },
      ],
    })

    await view.events.click(view.getByLabelText(`Remove ${file.name}`))

    await view.events.click(view.getByText('Delete'))

    expect(mockRemove.calls.resolve).toBe(0)

    expect(
      view.queryByRole('button', { name: 'foo.png' }),
      'file is removed',
    ).not.toBeInTheDocument()
  })

  it('cannot add file, if the field is disabled', async () => {
    const view = renderFileInput({
      multiple: true,
      value: [],
      disabled: true,
    })

    const clickEvent = vi.fn()
    HTMLInputElement.prototype.click = clickEvent

    const fileButton = view.getByRole('button', { name: 'Attach files' })
    expect(fileButton).toBeDisabled()
    await view.events.click(fileButton)
    expect(clickEvent).not.toHaveBeenCalled()
  })

  it('files have spinner while uploading', async () => {
    const file = new File([], 'foo.png', { type: 'image/png' })
    const uploadedFileQuery: FormUploadCacheAddMutation = {
      formUploadCacheAdd: {
        __typename: 'FormUploadCacheAddPayload',
        uploadedFiles: [
          {
            __typename: 'StoredFile',
            id: '1',
            name: file.name,
            size: file.size,
            type: file.type,
          },
        ],
      },
    }
    const mockAdd = mockGraphQLApi(FormUploadCacheAddDocument).willResolve(null)
    const view = renderFileInput()
    const { promise, resolve } = createDeferred<{
      data: FormUploadCacheAddMutation
    }>()
    mockAdd.spies.resolve.mockResolvedValue(promise)

    await view.events.upload(view.getByTestId('fileInput'), [file])
    expect(await view.findByLabelText('Uploading file: foo.png')).toBeInTheDocument()

    resolve({ data: uploadedFileQuery })
    expect(await view.findByRole('button', { name: 'Preview foo.png' })).toBeInTheDocument()
  })

  it('hide upload button, if file got uploaded and multiple is false', async () => {
    const file = new File([], 'foo.png', { type: 'image/png' })
    Object.defineProperty(file, 'size', { value: 300 })
    const view = renderFileInput({
      multiple: false,
      value: [
        {
          name: file.name,
          size: file.size,
          type: file.type,
        },
      ],
    })
    // Should be not in the "dom" if a file got uploaded
    expect(view.queryByRole('button', { name: 'Attach file' })).not.toBeInTheDocument()
  })

  it('omits upload if file exceeds allowed size', async () => {
    const file = new File([], 'foo.png', { type: 'image/png' })
    Object.defineProperty(file, 'size', { value: 6 * 1024 * 1024 })
    const allowedFiles = [
      {
        label: __('Image file'),
        types: ['image/jpeg', 'image/png'],
        size: 5 * 1024 * 1024,
      },
    ]
    const props = {
      node: createNode({
        type: 'input',
        name: 'input-test',
      }),
      allowedFiles,
    }

    const { view } = await uploadFiles([file], props, { skipWait: true })

    expect(
      view.getByText('File is too big. Image file has to be 5120 KB or smaller.'),
    ).toBeInTheDocument()
  })

  describe('dropping files', () => {
    const pdfFile = () => new File(['%PDF'], 'report.pdf', { type: 'application/pdf' })
    const exeFile = () => new File(['MZ'], 'setup.exe', { type: 'application/x-msdownload' })

    const mockUpload = (...files: File[]) =>
      mockGraphQLApi(FormUploadCacheAddDocument).willResolve({
        formUploadCacheAdd: {
          uploadedFiles: files.map((file, index) => ({
            id: String(index + 1),
            name: file.name,
            size: file.size,
            type: file.type,
          })),
        },
      })

    beforeEach(() => {
      useNotifications().clearAllNotifications()
    })

    it('adds the accepted files and names the rejected ones in a toast', async () => {
      const mockAdd = mockUpload(pdfFile())
      const view = renderFileInput({ multiple: true, accept: 'text/plain, application/pdf' })

      await dropFiles(view, [pdfFile(), exeFile()])
      await waitUntil(() => mockAdd.calls.resolve)

      expect(mockAdd.spies.resolve).toHaveBeenCalledWith(
        expect.objectContaining({ files: [expect.objectContaining({ name: 'report.pdf' })] }),
      )
      expect(notificationMessages()).toEqual([
        {
          message: '"%s" cannot be added. This file type is not allowed here.',
          messagePlaceholder: ['setup.exe'],
        },
      ])
    })

    it('adds nothing when no dropped file is accepted', async () => {
      const mockAdd = mockUpload()
      const view = renderFileInput({ multiple: true, accept: 'application/pdf' })

      await dropFiles(view, [exeFile()])

      expect(notificationMessages()).toHaveLength(1)
      expect(mockAdd.spies.resolve).not.toHaveBeenCalled()
    })

    it('adds nothing when several files are dropped on a single file field', async () => {
      const mockAdd = mockUpload()
      const view = renderFileInput({ multiple: false })

      await dropFiles(view, [pdfFile(), pdfFile()])

      expect(notificationMessages()).toEqual([
        { message: 'This field allows only one file.', messagePlaceholder: undefined },
      ])
      expect(mockAdd.spies.resolve).not.toHaveBeenCalled()
    })

    it('adds nothing when a dropped file exceeds the allowed size', async () => {
      const file = pdfFile()
      Object.defineProperty(file, 'size', { value: 6 * 1024 * 1024 })

      const mockAdd = mockUpload()
      const view = renderFileInput({
        multiple: true,
        allowedFiles: [
          { label: __('PDF file'), types: ['application/pdf'], size: 5 * 1024 * 1024 },
        ],
      })

      await dropFiles(view, [file])

      expect(
        await view.findByText('File is too big. PDF file has to be 5120 KB or smaller.'),
      ).toBeInTheDocument()
      expect(mockAdd.spies.resolve).not.toHaveBeenCalled()
    })

    it('takes no drop while the field is disabled', async () => {
      const mockAdd = mockUpload()
      const view = renderFileInput({ multiple: true, disabled: true })

      await nextTick()

      const input = view.getByTestId('fileInput')
      const dragOver = createEvent.dragOver(input, {
        dataTransfer: { items: [{ kind: 'file', type: 'application/pdf' }], types: ['Files'] },
      })
      await fireEvent(input, dragOver)

      // Mobile has no window-level listener, so the field itself keeps the browser from opening the file.
      expect(dragOver.defaultPrevented, 'browser default prevented').toBe(true)

      await dropFiles(view, [pdfFile()])

      expect(notificationMessages()).toHaveLength(0)
      expect(mockAdd.spies.resolve).not.toHaveBeenCalled()
    })

    it('shows no drop zone on mobile', async () => {
      const view = renderFileInput({ multiple: true })

      expect(useSharedVisualConfig().fieldFile?.dropZoneComponent).toBeUndefined()

      await dropFiles(view, [])

      expect(view.queryByTestId('dropZone')).not.toBeInTheDocument()
    })
  })
})
