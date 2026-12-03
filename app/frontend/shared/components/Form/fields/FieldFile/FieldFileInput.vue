<!-- Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/ -->
<script setup lang="ts">
import { useDropZone } from '@vueuse/core'
import { partition } from 'lodash-es'
import { useTemplateRef } from 'vue'
import { toRef, computed, ref } from 'vue'

import { NotificationTypes } from '#shared/components/CommonNotifications/types.ts'
import { useNotifications } from '#shared/components/CommonNotifications/useNotifications.ts'
import type { FormFieldContext } from '#shared/components/Form/types/field.ts'
import { useConfirmation } from '#shared/composables/useConfirmation.ts'
import { useSharedVisualConfig } from '#shared/composables/useSharedVisualConfig.ts'
import { MutationHandler } from '#shared/server/apollo/handler/index.ts'
import { convertFileList, isFileTypeAccepted } from '#shared/utils/files.ts'

import { useFileUploadProcessing } from '../../composables/useFileUploadProcessing.ts'

import { useFileValidation } from './composable/useFileValidation.ts'
import { useFormUploadCacheAddMutation } from './graphql/mutations/uploadCache/add.api.ts'
import { useFormUploadCacheRemoveMutation } from './graphql/mutations/uploadCache/remove.api.ts'
import { getFileClasses } from './initializeFileClasses.ts'

import type { FieldFileLoading, FieldFileProps, FieldFileUploaded, FileUploaded } from './types.ts'

export interface Props {
  context: FormFieldContext<FieldFileProps>
}

const props = defineProps<Props>()

const contextReactive = toRef(props, 'context')

const { validateFileSize } = useFileValidation()

// TODO: later we need to check how file content from prefilled upload cache is working
// Switch to direct url for preview?
const uploadFiles = computed<FileUploaded[]>({
  get() {
    return contextReactive.value._value || []
  },
  set(value) {
    props.context.node.input(value)
  },
})

const contentFiles = ref<Record<string, string>>({})
const loadingFiles = ref<FieldFileLoading[]>([])

// Kept out of the form value: committing the flag would count as a change and
//  trigger the form updater while the removal is still in flight.
const processingFileIds = ref(new Set<string>())

// TODO: We improved now the upload cache endpoint also working for show, so maybe we could use this for preview.
const uploadFilesWithContent = computed<FieldFileUploaded[]>(() => {
  return uploadFiles.value.map((file) => {
    const content = contentFiles.value[file.id]
    const isProcessing = processingFileIds.value.has(file.id)
    return { ...file, content, isProcessing }
  })
})

const addFileMutation = new MutationHandler(useFormUploadCacheAddMutation())
const addFileLoading = addFileMutation.loading()

const removeFileMutation = new MutationHandler(useFormUploadCacheRemoveMutation())
const removeFileLoading = addFileMutation.loading()

const canInteract = computed(
  () => !props.context.disabled && !addFileLoading.value && !removeFileLoading.value,
)

const { setFileUploadProcessing, removeFileUploadProcessing } = useFileUploadProcessing(
  props.context.formId,
  props.context.node.name,
)

const fileInput = useTemplateRef('file-input')

const reset = () => {
  loadingFiles.value = []
  const input = fileInput.value
  if (!input) return
  input.value = ''
  input.files = null

  removeFileUploadProcessing()
}

const loadFiles = async (files: FileList | File[]) => {
  loadingFiles.value = Array.from(files || []).map((file) => ({
    name: file.name,
    size: file.size,
    type: file.type,
  }))

  setFileUploadProcessing()

  const uploads = await convertFileList(files)

  const data = await addFileMutation
    .send({
      formId: props.context.formId,
      files: uploads,
    })
    .catch(() => {
      reset()
    })

  const uploadedFiles = data?.formUploadCacheAdd?.uploadedFiles

  if (!uploadedFiles) {
    reset()
    return
  }

  const previewableFile = uploadedFiles.reduce(
    (filesContent: Record<string, string>, file, index) => {
      filesContent[file.id] = uploads[index].content
      return filesContent
    },
    {},
  )

  contentFiles.value = { ...contentFiles.value, ...previewableFile }
  uploadFiles.value = [...uploadFiles.value, ...uploadedFiles]

  reset()
}

// eslint-disable-next-line vue/no-mutating-props
Object.assign(props.context, {
  uploadFiles: loadFiles,
})

const hasAllowedSizes = (files: FileList | File[]) =>
  !props.context.allowedFiles ||
  validateFileSize(props.context.node, files, props.context.allowedFiles)

const onFileChanged = async ($event: Event) => {
  const input = $event.target as HTMLInputElement

  const { files } = input
  if (!files || !hasAllowedSizes(files)) return

  await loadFiles(files)
}

const { waitForConfirmation } = useConfirmation()

const removeFile = async (file: FileUploaded) => {
  const fileId = file.id
  const confirmed = await waitForConfirmation(__('Are you sure you want to delete "%s"?'), {
    textPlaceholder: [file.name],
    buttonLabel: __('Delete'),
    buttonVariant: 'danger',
  })

  if (!confirmed) return

  if (!fileId) {
    uploadFiles.value = uploadFiles.value.filter((elem) => elem !== file)
    return
  }

  processingFileIds.value.add(fileId)

  removeFileMutation
    .send({ formId: props.context.formId, fileIds: [fileId] })
    .then((data) => {
      if (data?.formUploadCacheRemove?.success) {
        uploadFiles.value = uploadFiles.value.filter((elem) => elem.id !== fileId)
      }
    })
    .finally(() => {
      processingFileIds.value.delete(fileId)
    })
}

const uploadTitle = computed(() => {
  if (!props.context.multiple) return __('Attach file')
  if (uploadFiles.value.length === 0) return __('Attach files')

  return __('Attach another file')
})

const reachedUploadLimit = computed(() => {
  return (
    !props.context.multiple && (uploadFiles.value.length >= 1 || loadingFiles.value.length >= 1)
  )
})

const classMap = getFileClasses()
const { fieldFile: fieldFileConfig } = useSharedVisualConfig()

const hasFiles = computed(() => Boolean(uploadFiles.value.length || loadingFiles.value.length))

const showDivider = computed(() => {
  return classMap.divider && !reachedUploadLimit.value && hasFiles.value
})

const canTakeFiles = computed(() => canInteract.value && !reachedUploadLimit.value)

const dropZoneLabel = computed(() =>
  props.context.multiple ? __('Drop files here') : __('Drop file here'),
)

// The drop zone label takes the place of the field content, which keeps its space so the field does
//   not change height.
const isDropZoneRevealed = ref(false)

const { notify } = useNotifications()

const onDrop = (files: File[] | null) => {
  if (!files) return

  if (!props.context.multiple && files.length > 1) {
    notify({
      id: 'field-file-only-one-file',
      type: NotificationTypes.Warn,
      message: __('This field allows only one file.'),
    })
    return
  }

  const [acceptedFiles, rejectedFiles] = partition(files, (file) =>
    isFileTypeAccepted(file, props.context.accept),
  )

  if (rejectedFiles.length) {
    notify({
      id: 'field-file-type-not-allowed',
      type: NotificationTypes.Warn,
      message: __('"%s" cannot be added. This file type is not allowed here.'),
      messagePlaceholder: [rejectedFiles.map((file) => file.name).join(', ')],
    })
  }

  if (!acceptedFiles.length || !hasAllowedSizes(acceptedFiles)) return

  loadFiles(acceptedFiles)
}

const dropZoneElement = useTemplateRef('drop-zone')

// Checked on drop rather than with `dataTypes`, which skips a rejected file without a word.
const { isOverDropZone } = useDropZone(dropZoneElement, {
  checkValidity: () => canTakeFiles.value && !fieldFileConfig?.isDragFromPage?.(),
  // A refused drop would otherwise open the file in place of the app where no window-level
  //   listener catches it, as on mobile.
  preventDefaultForUnhandled: true,
  onDrop,
})
</script>

<template>
  <div ref="drop-zone" class="relative isolate" :class="context.classes.input">
    <component
      :is="fieldFileConfig?.listComponent"
      v-if="hasFiles"
      :files="uploadFilesWithContent"
      :loading-files="loadingFiles"
      :can-interact="canInteract"
      :class="{ 'pb-4': reachedUploadLimit, invisible: isDropZoneRevealed }"
      @remove="removeFile"
    />
    <div v-if="showDivider" class="w-full px-2.5" :class="{ invisible: isDropZoneRevealed }">
      <hr class="h-px w-full border-0" :class="classMap.divider" />
    </div>
    <div class="w-full p-1 text-center">
      <component
        :is="fieldFileConfig?.buttonComponent"
        v-if="!reachedUploadLimit"
        :class="[classMap.button, { invisible: isDropZoneRevealed }]"
        type="button"
        size="medium"
        variant="secondary"
        prefix-icon="attachment"
        :disabled="!canInteract"
        @click="canInteract && fileInput?.click()"
      >
        {{ $t(uploadTitle) }}
      </component>
      <input
        :id="context.id"
        ref="file-input"
        data-test-id="fileInput"
        type="file"
        :name="context.node.name"
        :aria-describedby="context.describedBy"
        v-bind="context.attrs"
        class="hidden"
        tabindex="-1"
        aria-hidden="true"
        :accept="context.accept"
        :capture="context.capture"
        :multiple="context.multiple"
        @change="canInteract && onFileChanged($event)"
      />
    </div>
    <component
      :is="fieldFileConfig.dropZoneComponent"
      v-if="fieldFileConfig?.dropZoneComponent && canTakeFiles"
      :active="isOverDropZone"
      :label="dropZoneLabel"
      @reveal="isDropZoneRevealed = $event"
    />
  </div>
</template>
