// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { getHTMLFromFragment, type Extensions } from '@tiptap/core'
import { computed } from 'vue'

import type { LoadImagesOptions } from '#shared/components/Form/fields/FieldEditor/types.ts'
import { convertInlineImages } from '#shared/components/Form/fields/FieldEditor/utils.ts'
import { getNodeByName } from '#shared/components/Form/utils.ts'
import { allowedImageTypes, type ImageFileData } from '#shared/utils/files.ts'
import log from '#shared/utils/log.ts'

import type { Transaction } from '@tiptap/pm/state'
import type { Editor } from '@tiptap/vue-3'

export const useAttachments = (extensions: Extensions, formId: string) => {
  const hasImageExtension = computed(() => {
    return extensions.some((extension) => extension.name === 'image')
  })

  // Reading and scaling an image takes a moment, in which the editor does not hold it yet.
  const imagesOnTheirWay = new Set<{
    images: Promise<ImageFileData[]>
    isTaken: boolean
    position?: number
  }>()

  const inlineImagesInEditor = (editor: Editor, files: File[], position?: number) => {
    const entry = { images: convertInlineImages(files, editor.view.dom), isTaken: false, position }

    // Text typed meanwhile moves the place the files were dropped on.
    const followPosition = ({ transaction }: { transaction: Transaction }) => {
      if (entry.position !== undefined) entry.position = transaction.mapping.map(entry.position)
    }

    if (position !== undefined) editor.on('transaction', followPosition)

    imagesOnTheirWay.add(entry)

    entry.images
      .finally(() => {
        imagesOnTheirWay.delete(entry)
        editor.off('transaction', followPosition)
      })
      .then((images) => {
        if (entry.isTaken || editor?.isDestroyed) return
        editor?.commands.setImages(images, entry.position)
      })
  }

  // The images go where the cursor is now, as if they had arrived: appended to the content's HTML,
  //   they would lose a line break before them, which the HTML of a line does not end with. Dropped
  //   images go where they were dropped.
  const takeContentWithImagesOnTheirWay = (editor: Editor) => {
    if (!imagesOnTheirWay.size) return undefined

    const { state } = editor

    const taken = [...imagesOnTheirWay].map(async (entry) => {
      entry.isTaken = true

      // Read now: the position keeps following the editor, which moves on from this state.
      const { position } = entry

      return { position, read: await entry.images.catch(() => []) }
    })

    return Promise.all(taken).then((drops) => {
      const { tr } = state
      const { from, to } = state.selection

      const toContent = (read: ImageFileData[]) => [
        ...read.map(({ content, name, type }) =>
          state.schema.nodes.image.create({ src: content, alt: name, type }),
        ),
        state.schema.nodes.paragraph.create(),
      ]

      // Like `setImages`, with the paragraph after them; with no image read, the content stays.
      //   One replacement for all images at the selection, a second one would replace the first.
      const atSelection = drops
        .filter(({ position }) => position === undefined)
        .flatMap(({ read }) => read)
      if (atSelection.length) tr.replaceWith(from, to, toContent(atSelection))

      drops.forEach(({ read, position }) => {
        if (position === undefined || !read.length) return

        tr.insert(tr.mapping.map(position), toContent(read))
      })

      return getHTMLFromFragment(tr.doc.content, state.schema)
    })
  }

  const addFilesToAttachments = (files: File[]) => {
    const attachmentsContext = getNodeByName(formId, 'attachments')?.context as unknown as
      | { uploadFiles?: (files: File[]) => void }
      | undefined
    if (attachmentsContext && !attachmentsContext.uploadFiles) {
      log.error(
        '[FieldEditorInput] Attachments field was found, but it doesn\'t provide "uploadFiles" method.',
      )
    } else {
      attachmentsContext?.uploadFiles?.(files)
    }
  }

  const imagesMimeType = allowedImageTypes()

  const loadFiles = (
    files: FileList | File[] | null | undefined,
    editor: Editor | undefined,
    options: LoadImagesOptions,
  ) => {
    if (!files) {
      return false
    }

    const inlineImages: File[] = []
    const otherFiles: File[] = []

    for (const file of files) {
      if (imagesMimeType.includes(file.type)) {
        inlineImages.push(file)
      } else {
        otherFiles.push(file)
      }
    }

    if (inlineImages.length && editor) {
      inlineImagesInEditor(editor, inlineImages, options.position)
    }

    if (options.attachNonInlineFiles && otherFiles.length) {
      addFilesToAttachments(otherFiles)
    }

    return Boolean(inlineImages.length || (options.attachNonInlineFiles && otherFiles.length))
  }

  return {
    hasImageExtension,
    loadFiles,
    takeContentWithImagesOnTheirWay,
  }
}
