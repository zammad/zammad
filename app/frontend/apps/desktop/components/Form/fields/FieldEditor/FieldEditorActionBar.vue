<!-- Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/ -->

<script setup lang="ts">
import { computed, nextTick, shallowRef, toRef, ref, defineAsyncComponent, watch } from 'vue'

import useEditorActionHelper from '#shared/components/Form/fields/FieldEditor/composables/useEditorActionHelper.ts'
import { EXTENSION_NAME as TEXT_TOOL_EXTENSION_NAME } from '#shared/components/Form/fields/FieldEditor/extensions/AiAssistantTextTools.ts'
import type {
  EditorButton,
  EditorContentType,
  EditorCustomExtensions,
  FieldEditorProps,
} from '#shared/components/Form/fields/FieldEditor/types.ts'
import type { FormFieldContext } from '#shared/components/Form/types/field.ts'
import { useApplicationStore } from '#shared/stores/application.ts'

import useEditorActions from '#desktop//components/Form/fields/FieldEditor/useEditorActions.ts'
import CommonPopover from '#desktop/components/CommonPopover/CommonPopover.vue'
import { usePopover } from '#desktop/components/CommonPopover/usePopover.ts'
import CommonPopoverMenu from '#desktop/components/CommonPopoverMenu/CommonPopoverMenu.vue'
import CommonPopoverMenuItem from '#desktop/components/CommonPopoverMenu/CommonPopoverMenuItem.vue'
import { useFieldEditorOptions } from '#desktop/components/Form/fields/FieldEditor/useFieldEditorOptions.ts'

import ActionToolbar from './FieldEditorActionBar/ActionToolbar.vue'

import type { Selection } from '@tiptap/pm/state'
import type { Editor } from '@tiptap/vue-3'
import type { Except } from 'type-fest'
import type { Component } from 'vue'

const props = withDefaults(
  defineProps<{
    editor?: Editor
    contentType: EditorContentType
    visible: boolean
    disabledExtensions?: EditorCustomExtensions[]
    formContext?: FormFieldContext<FieldEditorProps>
    isInlineMode?: boolean
  }>(),
  {
    disabledExtensions: () => [],
  },
)

defineEmits<{
  hide: [boolean?]
  blur: []
}>()

const AiAssistantTextToolsLoadingBanner = defineAsyncComponent(
  () =>
    import('#shared/components/Form/fields/FieldEditor/features/ai-assistant-text-tools/AiAssistantLoadingBanner/AiAssistantLoadingBanner.vue'),
)

const editor = toRef(props, 'editor')

const hideActionBarLocally = ref(false)

const { isActive } = useEditorActionHelper(editor)

const { actions } = useEditorActions(editor, props.contentType, props.disabledExtensions)

const { popover, popoverTarget, isOpen, open, close } = usePopover()

const subMenuPopoverContent = shallowRef<Component | Except<EditorButton, 'subMenu'>[]>()

// Kept here, as the alert is gone while there is no notice: the notice the user dismissed stays
// away when it comes back, until another notice was shown in between.
const dismissedNoticeKey = ref<string>()

watch(
  () => props.formContext?.notice,
  (current) => {
    if (current && current.key !== dismissedNoticeKey.value) dismissedNoticeKey.value = undefined
  },
)

const notice = computed(() => {
  const current = props.formContext?.notice
  if (!current || current.key === dismissedNoticeKey.value) return undefined

  return current
})

const dismissNotice = () => {
  dismissedNoticeKey.value = notice.value?.key
}

let currentSelection: Selection | undefined

watch(isOpen, (isOpen) => {
  if (!popoverTarget.value) return

  const classes = ['bg-blue-800!', 'text-white']

  if (isOpen) {
    popoverTarget.value.classList.add(...classes)
    return
  }
  popoverTarget.value.classList.remove(...classes)
})

const handleButtonClick = (action: EditorButton, event: MouseEvent) => {
  if (!action.subMenu) return

  // Save selection before opening the popover
  if (editor.value && !editor.value.state.selection.empty) {
    currentSelection = editor.value?.state.selection
  }

  subMenuPopoverContent.value = action.subMenu
  popoverTarget.value = event.currentTarget as HTMLDivElement
  popoverTarget.value.id = action.id

  nextTick(() => {
    open()
  })
}

const handleSubMenuClick = () => {
  close()
  editor.value?.commands.focus()

  // Restore selection after closing the popover
  if (editor.value && currentSelection) {
    editor.value.commands.setTextSelection(currentSelection)
    currentSelection = undefined
  }
}

const showAiAssistantTextToolsLoadingBanner = ref(false)

const config = toRef(useApplicationStore(), 'config')

const { zIndex } = useFieldEditorOptions()

watch(
  () => editor.value?.storage?.[TEXT_TOOL_EXTENSION_NAME]?.showAiTextLoader?.value,
  (showLoader) => {
    showAiAssistantTextToolsLoadingBanner.value = !!showLoader
    hideActionBarLocally.value = !!showLoader
  },
)
</script>

<template>
  <div
    class="sticky top-(--top-header-height) z-30 -order-1 border-x border-t border-blue-200 bg-neutral-50 ltr:left-0 rtl:right-0 dark:border-gray-700 dark:bg-gray-500 formkit-alternative-background:bg-blue-200 dark:formkit-alternative-background:bg-gray-400"
  >
    <ActionToolbar
      v-show="!hideActionBarLocally"
      :editor="editor"
      :visible="visible"
      :is-active="isActive"
      :is-inline="isInlineMode"
      :actions="actions"
      @click-action="handleButtonClick"
      @blur="$emit('blur')"
      @hide="$emit('hide')"
    />

    <AiAssistantTextToolsLoadingBanner
      v-if="showAiAssistantTextToolsLoadingBanner && config.ai_assistance_text_tools"
      :editor="editor"
    />
    <CommonAlert
      v-if="notice"
      :key="notice.key"
      class="rounded-none! border-t border-blue-200 dark:border-gray-700"
      variant="info"
      dismissible
      @dismiss="dismissNotice"
    >
      {{ $t(notice.text, ...(notice.textPlaceholder || [])) }}
    </CommonAlert>

    <CommonPopover
      ref="popover"
      :owner="popoverTarget"
      orientation="autoVertical"
      placement="arrowStart"
      :z-index="zIndex"
      hide-arrow
      class="editor-action-popover"
    >
      <template v-if="Array.isArray(subMenuPopoverContent)">
        <CommonPopoverMenu
          :id="popoverTarget?.id"
          :popover="popover"
          :entity="editor"
          data-test-id="sub-menu-action-bar"
          @close="close"
        >
          <CommonPopoverMenuItem
            v-for="action in subMenuPopoverContent"
            :key="action.id"
            class="flex grow p-2.5 focus-visible-app-default first:rounded-t-[calc(var(--radius-lg)+3px)] last:rounded-b-[calc(var(--radius-lg)+3px)] hover:bg-blue-600 focus-visible:-outline-offset-1! active:bg-blue-800! active:**:text-white! hover:dark:bg-blue-900"
            :class="{
              'bg-blue-800! **:text-white!': isActive(
                action.activeName || action.name,
                action.attributes,
              ),
            }"
            :label-class="action.labelClass"
            :label="action.label"
            :icon="action.icon"
            :keyboard-shortcut="action.keyboardShortcut"
            variant="neutral"
            @click="
              (event: MouseEvent) => {
                action.command?.(event)
                close()
              }
            "
          />
        </CommonPopoverMenu>
      </template>
      <component
        :is="subMenuPopoverContent"
        v-else
        :id="popoverTarget?.id"
        ref="sub-menu-popover-content"
        :editor="editor"
        :content-type="contentType"
        :form-context="formContext"
        @action="handleSubMenuClick"
        @close="close"
      />
    </CommonPopover>
  </div>
</template>
