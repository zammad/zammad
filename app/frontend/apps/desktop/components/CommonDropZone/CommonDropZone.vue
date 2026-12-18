<!-- Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/ -->

<script setup lang="ts">
import { computed, onBeforeUnmount, watch } from 'vue'

import { canDropFileTypes } from '#shared/utils/files.ts'

import { useFileDragOverWindow } from '#desktop/composables/dragAndDrop/useFileDragOverWindow.ts'
import { useTransitionConfig } from '#desktop/composables/useTransitionConfig.ts'

export interface Props {
  /**
   * The MIME types of the files the field takes. A drag that carries none of them leaves the zone
   *   hidden, the drop goes elsewhere.
   */
  accept?: string[]
  active?: boolean
  label?: string
  /**
   * `outline` is for a zone over content that stays readable, like the text of an editor: no fill
   *   in either state, drawn on top of the content, with the corners of the box it outlines.
   */
  variant?: 'filled' | 'outline'
}

const props = withDefaults(defineProps<Props>(), {
  variant: 'filled',
})

const emit = defineEmits<{
  reveal: [revealed: boolean]
  'file-drag': [dragged: boolean]
}>()

const { isFileDragged, draggedFileTypes } = useFileDragOverWindow()

const isRevealed = computed(
  () =>
    isFileDragged.value &&
    (!props.accept || canDropFileTypes(draggedFileTypes.value, props.accept)),
)

// Lets the parent make room for the label, which only this component knows to be on screen. The
//   end of a drag waits for the fade-out, so label and content never overlap. A zone the parent
//   takes away has no fade-out to wait for.
watch(
  isRevealed,
  (revealed) => {
    if (revealed) emit('reveal', true)
  },
  { immediate: true },
)

// Also for a drag the zone stays hidden for: the parent still is no place for these files.
watch(isFileDragged, (dragged) => emit('file-drag', dragged), { immediate: true })

onBeforeUnmount(() => {
  emit('reveal', false)
  emit('file-drag', false)
})

const zoneClasses = computed(() => {
  if (props.variant === 'outline')
    return ['rounded-[inherit]', props.active ? 'border-blue-800' : 'border-muted']

  return [
    'rounded-lg -z-10',
    props.active ? 'border-blue-800 bg-blue-600 dark:bg-blue-900' : 'border-muted',
  ]
})

const { transitions } = useTransitionConfig()
</script>

<template>
  <!--
    Decorative: the field below takes the drag events and keeps its own click and keyboard route.
    The filled variant is drawn behind the field content, so its parent has to be `relative isolate`;
    the outline variant only needs a `relative` parent.
  -->
  <Transition :name="transitions.fadeQuick" @after-leave="emit('reveal', false)">
    <div
      v-if="isRevealed"
      class="pointer-events-none absolute inset-0 flex items-center justify-center border-2 border-dashed p-2.5"
      :class="zoneClasses"
      data-test-id="dropZone"
      aria-hidden="true"
    >
      <CommonLabel v-if="label" class="text-center" :class="{ 'text-contrast!': active }">
        {{ $t(label) }}
      </CommonLabel>
    </div>
  </Transition>
</template>
