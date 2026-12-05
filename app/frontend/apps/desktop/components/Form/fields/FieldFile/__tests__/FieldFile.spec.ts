// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { FormKit } from '@formkit/vue'
import { fireEvent, waitFor } from '@testing-library/vue'
import { nextTick } from 'vue'

import { renderComponent } from '#tests/support/components/index.ts'
import { mockApplicationConfig } from '#tests/support/mock-applicationConfig.ts'

import {
  mockFormUploadCacheAddMutation,
  waitForFormUploadCacheAddMutationCalls,
} from '#shared/components/Form/fields/FieldFile/graphql/mutations/uploadCache/add.mocks.ts'
import {
  mockFormUploadCacheRemoveMutation,
  waitForFormUploadCacheRemoveMutationCalls,
} from '#shared/components/Form/fields/FieldFile/graphql/mutations/uploadCache/remove.mocks.ts'
import { convertToGraphQLId } from '#shared/graphql/utils.ts'

import { listenToFileDrags } from '#desktop/composables/dragAndDrop/__tests__/support/listenToFileDrags.ts'

// The counterpart of this file lives in `shared/components/Form/fields/FieldFile`. Specs
//   under `shared/` always run in the mobile environment, so the desktop file list of the
//   very same field can only be exercised from here.

const mockWaitForConfirmation = vi.hoisted(() => vi.fn())

vi.mock('#shared/composables/useConfirmation.ts', () => ({
  useConfirmation: () => ({
    waitForConfirmation: mockWaitForConfirmation,
  }),
}))

const renderFileInput = (
  props: Record<string, unknown> = {},
  options: Parameters<typeof renderComponent>[1] = {},
) =>
  renderComponent(FormKit, {
    ...options,
    props: {
      id: 'file',
      type: 'file',
      name: 'file',
      label: 'File',
      formId: 'form',
      multiple: true,
      ...props,
    },
    form: true,
    router: true,
    flyout: true,
  })

const mockUpload = () =>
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

const uploadFiles = async (files: File[]) => {
  mockUpload()

  const view = renderFileInput()

  await view.events.upload(view.getByTestId('fileInput'), files)
  await waitForFormUploadCacheAddMutationCalls()

  return view
}

describe('Fields - FieldFile - desktop', () => {
  beforeEach(() => {
    mockWaitForConfirmation.mockResolvedValue(true)

    mockApplicationConfig({
      api_path: '/api',
      'active_storage.content_types_allowed_inline': ['image/png', 'image/jpeg'],
    })
  })

  it('renders uploaded files in a file list', async () => {
    const view = await uploadFiles([new File([], 'foo.png', { type: 'image/png' })])

    expect(view.getByRole('list', { name: 'Attached files' })).toBeInTheDocument()
    expect(view.getAllByRole('listitem')).toHaveLength(1)
    expect(view.container, 'text on button changed').toHaveTextContent('Attach another file')
  })

  it('opens previewable files and downloads the rest', async (ctx) => {
    ctx.skipConsole = true

    const view = await uploadFiles([
      new File([], 'foo.png', { type: 'image/png' }),
      new File([], 'foo.txt', { type: 'text/plain' }),
    ])

    expect(view.getByRole('button', { name: 'Preview foo.png' })).toBeInTheDocument()
    expect(view.getByRole('link', { name: 'Download foo.txt' })).toBeInTheDocument()
  })

  it('offers a separate download for previewable files', async () => {
    const view = await uploadFiles([new File([], 'foo.png', { type: 'image/png' })])

    // The data URI the field kept while uploading stands in for the not-yet-public
    //   attachment URL.
    expect(view.getByRole('link', { name: 'Download file: foo.png' })).toHaveAttribute(
      'href',
      'data:image/png;base64,',
    )
  })

  it('removes a file after confirmation', async () => {
    // Without this the auto mocker invents `success`, and the field only drops the file
    //   once the server confirms the removal.
    mockFormUploadCacheRemoveMutation({ formUploadCacheRemove: { success: true } })

    const view = await uploadFiles([new File([], 'foo.png', { type: 'image/png' })])

    await view.events.click(view.getByRole('button', { name: 'Remove file: foo.png' }))

    expect(mockWaitForConfirmation).toHaveBeenCalled()

    const calls = await waitForFormUploadCacheRemoveMutationCalls()

    expect(calls.at(-1)?.variables).toEqual({
      formId: 'form',
      fileIds: [convertToGraphQLId('Store', 1)],
    })

    expect(view.queryByRole('button', { name: 'Preview foo.png' })).not.toBeInTheDocument()
  })

  it('cannot interact with the list while the field is disabled', async () => {
    const view = renderFileInput({
      disabled: true,
      value: [
        {
          id: convertToGraphQLId('Store', 1),
          name: 'foo.png',
          size: 300,
          type: 'image/png',
        },
      ],
    })

    await view.events.click(view.getByRole('button', { name: 'Remove file: foo.png' }))

    expect(mockWaitForConfirmation, 'removal never starts').not.toHaveBeenCalled()
  })

  describe('drop zone', () => {
    // jsdom has no `DataTransfer`.
    const fileDrag = {
      dataTransfer: { items: [{ kind: 'file', type: 'image/png' }], types: ['Files'] },
    }

    beforeEach(listenToFileDrags)

    // The field listens only once its template ref is set, after the first render.
    const renderDropZone = async (props: Record<string, unknown> = {}) => {
      // The zone reports its end only once it has faded out.
      const view = renderFileInput(props, { global: { stubs: { transition: false } } })
      await nextTick()

      return { view, field: view.getByTestId('fileInput') }
    }

    it('reveals itself while a file is dragged over the window', async () => {
      const { view } = await renderDropZone()

      expect(view.queryByTestId('dropZone')).not.toBeInTheDocument()

      await fireEvent.dragEnter(document.body, fileDrag)

      // eslint-disable-next-line no-restricted-syntax -- the revealed and active states differ only in colour
      expect(await view.findByTestId('dropZone')).toHaveClass('border-muted')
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

    it('hides again when the file leaves the window', async () => {
      const { view } = await renderDropZone()

      await fireEvent.dragEnter(document.body, fileDrag)
      expect(await view.findByTestId('dropZone')).toBeInTheDocument()

      await fireEvent.dragLeave(document.body, fileDrag)

      await waitFor(() => expect(view.queryByTestId('dropZone')).not.toBeInTheDocument())
    })

    it('hides again when the file is dropped', async () => {
      mockUpload()

      const { view, field } = await renderDropZone()

      await fireEvent.dragEnter(field, fileDrag)
      expect(await view.findByTestId('dropZone')).toBeInTheDocument()

      await fireEvent.drop(field, {
        dataTransfer: {
          ...fileDrag.dataTransfer,
          files: [new File([], 'foo.png', { type: 'image/png' })],
        },
      })

      await waitFor(() => expect(view.queryByTestId('dropZone')).not.toBeInTheDocument())
      await waitForFormUploadCacheAddMutationCalls()
    })

    it('takes no file of a drag that starts in the page, for which it stays hidden', async () => {
      mockUpload()

      const { view, field } = await renderDropZone()

      // Chrome reports an image dragged from the page as a file.
      await fireEvent.dragStart(document.body)
      await fireEvent.dragEnter(field, fileDrag)
      await nextTick()

      expect(view.queryByTestId('dropZone')).not.toBeInTheDocument()

      await fireEvent.drop(field, {
        dataTransfer: {
          ...fileDrag.dataTransfer,
          files: [new File([], 'foo.png', { type: 'image/png' })],
        },
      })
      await nextTick()

      // A file the field takes is listed at once, while it uploads.
      expect(view.queryAllByRole('listitem')).toHaveLength(0)
    })

    it('stays hidden while the field is disabled', async () => {
      const { view } = await renderDropZone({ disabled: true })

      await fireEvent.dragEnter(document.body, fileDrag)
      await nextTick()

      expect(view.queryByTestId('dropZone')).not.toBeInTheDocument()
    })

    it('puts a label in place of the button while the field is empty', async () => {
      const { view } = await renderDropZone()

      await fireEvent.dragEnter(document.body, fileDrag)

      expect(await view.findByTestId('dropZone')).toHaveTextContent('Drop files here')
      // eslint-disable-next-line no-restricted-syntax -- the button keeps its space so the field does not change height
      expect(view.getByRole('button', { name: 'Attach files' })).toHaveClass('invisible')
    })

    it('names a single file on a single-file field', async () => {
      const { view } = await renderDropZone({ multiple: false })

      await fireEvent.dragEnter(document.body, fileDrag)

      expect(await view.findByTestId('dropZone')).toHaveTextContent('Drop file here')
    })

    it('puts the label in place of the attached files', async () => {
      const { view } = await renderDropZone({
        value: [
          { id: convertToGraphQLId('Store', 1), name: 'foo.png', size: 300, type: 'image/png' },
        ],
      })

      await fireEvent.dragEnter(document.body, fileDrag)

      expect(await view.findByTestId('dropZone')).toHaveTextContent('Drop files here')
      // The class sits on the list component's root, around the list itself.
      expect(
        view.getByRole('list', { name: 'Attached files' }).closest('.invisible'),
      ).toBeInTheDocument()
      // eslint-disable-next-line no-restricted-syntax -- the content keeps its space so the field does not change height
      expect(view.getByRole('button', { name: 'Attach another file' })).toHaveClass('invisible')
    })

    it('shows the button again once the file leaves the window', async () => {
      const { view } = await renderDropZone()

      await fireEvent.dragEnter(document.body, fileDrag)
      expect(await view.findByTestId('dropZone')).toBeInTheDocument()

      await fireEvent.dragLeave(document.body, fileDrag)

      await waitFor(() =>
        // eslint-disable-next-line no-restricted-syntax -- the button keeps its space so the field does not change height
        expect(view.getByRole('button', { name: 'Attach files' })).not.toHaveClass('invisible'),
      )
    })

    it('shows the button again after a dropped file is removed from a single-file field', async () => {
      mockUpload()
      mockFormUploadCacheRemoveMutation({ formUploadCacheRemove: { success: true } })

      const { view, field } = await renderDropZone({ multiple: false })

      await fireEvent.dragEnter(field, fileDrag)
      expect(await view.findByTestId('dropZone')).toBeInTheDocument()

      await fireEvent.drop(field, {
        dataTransfer: {
          ...fileDrag.dataTransfer,
          files: [new File([], 'foo.png', { type: 'image/png' })],
        },
      })
      await waitForFormUploadCacheAddMutationCalls()

      await view.events.click(await view.findByRole('button', { name: 'Remove file: foo.png' }))
      await waitForFormUploadCacheRemoveMutationCalls()

      // eslint-disable-next-line no-restricted-syntax -- the button keeps its space so the field does not change height
      expect(await view.findByRole('button', { name: 'Attach file' })).not.toHaveClass('invisible')
    })
  })
})
