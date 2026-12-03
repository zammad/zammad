<!-- Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/ -->
<script setup lang="ts">
import { useDropZone } from '@vueuse/core'
import { useTemplateRef, computed, ref, toRef } from 'vue'

import { NotificationTypes } from '#shared/components/CommonNotifications/types.ts'
import { useNotifications } from '#shared/components/CommonNotifications/useNotifications.ts'
import useValue from '#shared/components/Form/composables/useValue.ts'
import type { FormFieldContext } from '#shared/components/Form/types/field.ts'
import { i18n } from '#shared/i18n.ts'
import { allowedImageTypes, humanizeImageTypes, isFileTypeAccepted } from '#shared/utils/files.ts'

import CommonButton from '#desktop/components/CommonButton/CommonButton.vue'
import CommonDivider from '#desktop/components/CommonDivider/CommonDivider.vue'
import CommonDropZone from '#desktop/components/CommonDropZone/CommonDropZone.vue'
import { useFileDragOverWindow } from '#desktop/composables/dragAndDrop/useFileDragOverWindow.ts'

export interface Props {
  context: FormFieldContext<{
    placeholderImagePath?: string
  }>
}

const props = defineProps<Props>()

const contextReactive = toRef(props, 'context')

const { localValue } = useValue(contextReactive)

const imageUpload = computed<string>({
  get() {
    return localValue.value || ''
  },
  set(value) {
    localValue.value = value
  },
})

const imageUploadOrPlaceholder = computed<string>(() => {
  if (props.context.placeholderImagePath && !imageUpload.value) {
    return props.context.placeholderImagePath || ''
  }

  return imageUpload.value
})

const MAX_IMAGE_SIZE_IN_MB = 8

// The server stores SVG logos as they are, and only the logo is served with its own type.
const logoImageTypes = [...allowedImageTypes(), 'image/svg+xml']

const acceptedImageTypes = logoImageTypes.join(',')

const imageUploadInput = useTemplateRef('image-upload')

const reset = () => {
  imageUpload.value = ''
  const input = imageUploadInput.value
  if (!input) return
  input.value = ''
  input.files = null
}

const loadImages = async (files: FileList | File[] | null) => {
  Array.from(files || []).forEach((file) => {
    const reader = new FileReader()

    reader.onload = (e) => {
      if (!e.target || !e.target.result) return

      imageUpload.value = e.target.result as string
    }

    if (file.size && file.size > 1024 * 1024 * MAX_IMAGE_SIZE_IN_MB) {
      props.context.node.setErrors(
        i18n.t('File too big, max. %s MB allowed.', MAX_IMAGE_SIZE_IN_MB.toString()),
      )
      return
    }

    reader.readAsDataURL(file)
  })
}

const onFileChanged = async ($event: Event) => {
  const input = $event.target as HTMLInputElement
  const { files } = input
  if (files) await loadImages(files)
}

const canTakeFiles = computed(() => !props.context.disabled)

// The drop zone label takes the place of the field content, which keeps its space so the field does
//   not change height.
const isDropZoneRevealed = ref(false)

const { notify } = useNotifications()

const onDrop = (files: File[] | null) => {
  if (!files?.length) return

  if (files.length > 1) {
    notify({
      id: 'field-image-upload-only-one-file',
      type: NotificationTypes.Warn,
      message: __('This field allows only one file.'),
    })
    return
  }

  if (!isFileTypeAccepted(files[0], acceptedImageTypes)) {
    notify({
      id: 'field-image-upload-file-not-added',
      type: NotificationTypes.Warn,
      message: __('This file cannot be added. You can add images in these formats: %s.'),
      messagePlaceholder: [humanizeImageTypes(logoImageTypes)],
    })
    return
  }

  loadImages(files)
}

const dropZoneElement = useTemplateRef('drop-zone')

const { isDragFromPage } = useFileDragOverWindow()

// Checked on drop rather than with `dataTypes`, which skips a rejected file without a word.
const { isOverDropZone } = useDropZone(dropZoneElement, {
  checkValidity: () => canTakeFiles.value && !isDragFromPage(),
  onDrop,
})
</script>

<template>
  <div
    ref="drop-zone"
    class="relative isolate flex w-full flex-col items-center gap-2 p-2"
    :class="context.classes.input"
  >
    <template v-if="imageUploadOrPlaceholder">
      <div
        class="grid w-full grid-cols-[20px_auto_20px] items-center justify-items-center gap-2.5 p-2.5"
        :class="{ invisible: isDropZoneRevealed }"
      >
        <img
          class="col-start-2 max-h-32"
          :src="imageUploadOrPlaceholder"
          :alt="$t('Image preview')"
        />
        <CommonButton
          v-if="imageUpload"
          variant="remove"
          size="small"
          icon="x-lg"
          :aria-label="$t('Remove image')"
          @click="!context.disabled && reset()"
        />
      </div>
      <CommonDivider padding :class="{ invisible: isDropZoneRevealed }" />
    </template>
    <CommonButton
      variant="secondary"
      size="medium"
      prefix-icon="image"
      :class="{ invisible: isDropZoneRevealed }"
      :disabled="context.disabled"
      @click="!context.disabled && imageUploadInput?.click()"
      @blur="context.handlers.blur"
      >{{ $t('Upload image') }}</CommonButton
    >
    <input
      :id="context.id"
      ref="image-upload"
      data-test-id="imageUploadInput"
      type="file"
      :name="context.node.name"
      :disabled="context.disabled"
      class="hidden"
      :class="context.classes.input"
      tabindex="-1"
      aria-hidden="true"
      :aria-describedby="context.describedBy"
      :accept="acceptedImageTypes"
      v-bind="context.attrs"
      @change="!context.disabled && onFileChanged($event)"
    />
    <CommonDropZone
      v-if="canTakeFiles"
      :active="isOverDropZone"
      :label="__('Drop image file here')"
      @reveal="isDropZoneRevealed = $event"
    />
  </div>
</template>
