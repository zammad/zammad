<!-- Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/ -->

<script setup lang="ts">
import { useEditor, EditorContent } from '@tiptap/vue-3'
import { type Editor } from '@tiptap/vue-3'
import { useEventListener } from '@vueuse/core'
import { computed, onMounted, onUnmounted, ref, toRef, useTemplateRef, watch } from 'vue'

import { NotificationTypes } from '#shared/components/CommonNotifications/types.ts'
import { useNotifications } from '#shared/components/CommonNotifications/useNotifications.ts'
import { getButtonGroup } from '#shared/components/EntityAttributes/attributes/AttributeRichtext/initializeRichtextButtons.ts'
import useValue from '#shared/components/Form/composables/useValue.ts'
import { useAttachments } from '#shared/components/Form/fields/FieldEditor/composables/useAttachments.ts'
import { useFileDragOverElement } from '#shared/components/Form/fields/FieldEditor/composables/useFileDragOverElement.ts'
import { useSignatureHandling } from '#shared/components/Form/fields/FieldEditor/composables/useSignatureHandling.ts'
import { EXTENSION_NAME as knowledgeBaseMentionExtensionName } from '#shared/components/Form/fields/FieldEditor/extensions/KnowledgeBaseSuggestion.ts'
import { EXTENSION_NAME as textModuleExtensionName } from '#shared/components/Form/fields/FieldEditor/extensions/TextModuleSuggestion.ts'
import { EXTENSION_NAME as userMentionExtensionName } from '#shared/components/Form/fields/FieldEditor/extensions/UserMention.ts'
import {
  imageExtensionName,
  getCustomExtensions,
  getDisabledExtensionNames,
  getHtmlExtensions,
  getPlainExtensions,
  getReducedExtensions,
  PlaceholderExtensionName,
} from '#shared/components/Form/fields/FieldEditor/extensions.ts'
import { forgetInlineImages } from '#shared/components/Form/fields/FieldEditor/features/image-handler/inlineImageUploads.ts'
import FieldEditorFooter from '#shared/components/Form/fields/FieldEditor/FieldEditorFooter.vue'
import type {
  EditorContentType,
  EditorCustomExtensions,
  FieldEditorContext,
  FieldEditorProps,
} from '#shared/components/Form/fields/FieldEditor/types.ts'
import {
  getFieldEditorClasses,
  getEditorComponents,
} from '#shared/components/Form/initializeFieldEditor.ts'
import type { FormFieldContext } from '#shared/components/Form/types/field.ts'
import { useSessionStore } from '#shared/stores/session.ts'
import {
  allowedImageTypes,
  canDropFileTypes,
  getDraggedFileTypes,
  humanizeImageTypes,
} from '#shared/utils/files.ts'
import { htmlCleanup } from '#shared/utils/htmlCleanup.ts'
import testFlags from '#shared/utils/testFlags.ts'

import { TableKitExtensionName } from './extensions/TableKit.ts'
import { useInlineMode } from './useInlineMode.ts'

import type { EditorView } from '@tiptap/pm/view'

interface Props {
  context: FormFieldContext<FieldEditorProps>
}

const props = defineProps<Props>()

// A remounted editor of the same form and field must not count as ready before it is.
if (VITE_TEST_MODE)
  testFlags.clear(`${props.context.formId}.${props.context.node.name}.editor.ready`)

const placeholder = props.context.placeholder
  ? props.context.placeholder
  : props.context.inline
    ? __('Click to edit…')
    : ''

// The reduced set's HTML ends up where a block brings spacing of its own, like the message bubble
//   of the chat widget: the paragraphs become lines of the text.
const paragraphsAsLines = (html: string) => {
  const { body } = new DOMParser().parseFromString(html, 'text/html')

  // The direction belonged to the paragraph; on a line break or an image it says nothing.
  body.querySelectorAll('[dir]').forEach((element) => element.removeAttribute('dir'))

  return Array.from(body.children)
    .map((paragraph) => paragraph.innerHTML)
    .join('<br>')
    .replace(/^(<br>)+|(<br>)+$/g, '')
}

// The way back: each line becomes a paragraph again. Written as lines, a break before an image or a
//   link would not survive the cleanup of the HTML, which takes it for one before a block.
const linesAsParagraphs = (html: string) => {
  const { body } = new DOMParser().parseFromString(html, 'text/html')

  if (body.querySelector(':scope > p')) return html

  const lines: Node[][] = [[]]

  body.childNodes.forEach((node) => {
    if (node.nodeName === 'BR') lines.push([])
    else lines.at(-1)!.push(node)
  })

  return lines
    .map((nodes) => {
      const paragraph = document.createElement('p')

      paragraph.append(...nodes)

      return paragraph.outerHTML
    })
    .join('')
}

const htmlAsContent = (html: string) =>
  props.context.extensionSet === 'reduced' ? paragraphsAsLines(html) : html

const getEditorContent = (editor: Editor, type: EditorContentType) => {
  if (type === 'text/plain') return editor.getText()
  if (editor.isEmpty) return ''

  return htmlAsContent(editor.getHTML())
}

const { actionBar: actionBarComponent, dropZone: dropZoneComponent } = getEditorComponents()

const reactiveContext = toRef(props, 'context')
const { currentValue } = useValue(reactiveContext)

const disabledExtensions = getDisabledExtensionNames(props.context.meta, props.context.extensionSet)

const disableExtension = (extensionName: EditorCustomExtensions | string) => {
  if (disabledExtensions.includes(extensionName)) return
  disabledExtensions.push(extensionName)
}

const contentType = computed<EditorContentType>(() => props.context.contentType || 'text/html')

const isPlainText = computed(() => contentType.value === 'text/plain')

// Disable user mention and image extensions in plain text mode.
if (isPlainText.value) {
  disableExtension(userMentionExtensionName)
  disableExtension(imageExtensionName)
}

const { hasPermission } = useSessionStore()

const customExtensions = getCustomExtensions(reactiveContext)

// Disable all custom extensions and tables for the basic set.
if (props.context.extensionSet === 'basic') {
  customExtensions.forEach((extension) =>
    disableExtension(extension.name as EditorCustomExtensions),
  )

  disableExtension(TableKitExtensionName)
}

const isReduced = props.context.extensionSet === 'reduced'

const toEditorHtml = (html: string) => htmlCleanup(isReduced ? linesAsParagraphs(html) : html)

const clipboardHtmlHasText = (clipboardData: DataTransfer) => {
  const html = clipboardData.getData('text/html')
  if (!html) return false

  return Boolean(new DOMParser().parseFromString(html, 'text/html').body.textContent?.trim())
}

// The reduced set keeps the image, the text modules and the knowledge base answers: no signature,
//   user mentions or AI tools.
const reducedExtensionNames = new Set([
  imageExtensionName,
  textModuleExtensionName,
  knowledgeBaseMentionExtensionName,
])

if (isReduced) {
  customExtensions.forEach((extension) => {
    if (!reducedExtensionNames.has(extension.name))
      disableExtension(extension.name as EditorCustomExtensions)
  })
}

if (placeholder === '') disableExtension(PlaceholderExtensionName)

// TODO: extensions are in general not reactive in TipTap, we need to check if all things are working as expected.
// TODO: Maybe we need a re-creation of the editor in some edge cases... plain <-> html (check against simple channels...)
const editorExtensions = computed(() => {
  const getBaseExtensions = () => {
    if (isPlainText.value) return getPlainExtensions
    if (isReduced) return getReducedExtensions

    return getHtmlExtensions
  }

  const baseExtensions = getBaseExtensions()(placeholder, props.context?.meta)

  const availableExtensions = [...baseExtensions, ...customExtensions].filter((extension) => {
    const { name, options } = extension

    if (disabledExtensions.includes(name as EditorCustomExtensions)) return false
    if (options?.permission && !hasPermission(options.permission)) return false

    return true
  })

  return availableExtensions
})

const showActionBar = ref(false)
const editorValue = ref<string>(VITE_TEST_MODE ? props.context._value : '')

const { hasImageExtension, loadFiles, takeContentWithImagesOnTheirWay } = useAttachments(
  editorExtensions.value,
  props.context.formId,
)

const { notify } = useNotifications()

const imageTypes = allowedImageTypes()

const isAllowedImage = (file: File) => imageTypes.includes(file.type)

// The reduced set has no attachments to take any other file, so it says so instead of ignoring it.
const rejectFiles = () =>
  notify({
    id: 'editor-file-not-added',
    type: NotificationTypes.Warn,
    message: __('This file cannot be added. You can add images in these formats: %s.'),
    messagePlaceholder: [humanizeImageTypes(imageTypes)],
  })

const pasteFilesInstead = (event: ClipboardEvent, currentEditor: Editor | undefined) => {
  const { clipboardData } = event
  if (!clipboardData || clipboardHtmlHasText(clipboardData)) return false

  const files = Array.from(clipboardData.items)
    .filter((item) => item.kind === 'file')
    .map((item) => item.getAsFile())
    .filter((file): file is File => file !== null)

  if (!files.length) return false

  event.preventDefault()

  const image = files.find(isAllowedImage)

  if (image) loadFiles([image], currentEditor, { attachNonInlineFiles: false })
  else rejectFiles()

  return true
}

const dropFilesInstead = (
  event: DragEvent,
  currentEditor: Editor | undefined,
  position: number | undefined,
) => {
  const files = Array.from(event.dataTransfer?.files || [])
  if (!files.length) return false

  event.preventDefault()

  const images = files.filter(isAllowedImage)

  if (images.length) loadFiles(images, currentEditor, { attachNonInlineFiles: false, position })
  if (images.length < files.length) rejectFiles()

  return true
}

const isDropZone = computed(
  () => Boolean(dropZoneComponent) && hasImageExtension.value && !props.context.disabled,
)

// A dragged image carries its file too. A drag that ended outside of the editor can leave `dragging`
//   set, an OS file drag has no HTML.
const isDragFromEditor = (view: EditorView, event: DragEvent) =>
  !!view.dragging && !!event.dataTransfer?.types.includes('text/html')

// Only images go where they are dropped. ProseMirror claims every drag, one it skips is refused by
//   the window, so no drop follows.
const refusesFileDrag = (view: EditorView, event: DragEvent) =>
  isDropZone.value &&
  !isDragFromEditor(view, event) &&
  !canDropFileTypes(getDraggedFileTypes(event.dataTransfer), imageTypes)

// Where the drop cursor shows the files to land. ProseMirror asks before it moves the selection
//   there, and the images are read only afterwards.
const getDropPosition = (view: EditorView, event: DragEvent) =>
  view.posAtCoords({ left: event.clientX, top: event.clientY })?.pos

const wrapperElement = useTemplateRef('wrapper')

const {
  isInlineMode,
  isSubmitting,
  isEditing,
  onWrapperClick,
  handleCancel,
  handleChange,
  labelInlineDesktopClasses,
  containerInlineDesktopClasses,
  wrapperInlineDesktopClasses,
  inputInlineDesktopTextStyles,
} = useInlineMode(toRef(props, 'context'), wrapperElement)

// Tracks edits since the last external content write, to distinguish an opening
//   document setup (reset the cursor on signature apply) from an in-session change
//   like a group switch while typing (keep the cursor position). The signature
//   apply itself also emits an editor update - it must not count as a user edit.
let userHasEditedContent = false
let applyingSignature = false

const editor = useEditor({
  extensions: editorExtensions.value,
  textDirection: 'auto',
  editorProps: {
    attributes: {
      role: 'textbox',
      'aria-labelledby': `label-${props.context.id}`,
      'aria-multiline': 'true',
      name: props.context.node.name,
      id: props.context.id,
      // Carries the field's padding: in the container's padding, a drop or a click would miss the editor.
      class: props.context.classes.input,
      'data-value': editorValue.value, // for testing, do not delete
      'data-form-id': props.context.formId,
    },
    // add inlined files
    handlePaste(view, event) {
      if (!hasImageExtension.value) return

      // "Copy image" puts the picture's HTML, pointing elsewhere, before the picture itself. The
      //   reduced set keeps no image from elsewhere, so it takes the picture, as the old interface does.
      if (isReduced) return pasteFilesInstead(event, editor.value)

      const items = Array.from(event.clipboardData?.items || [])
      for (const item of items) {
        if (item.type.startsWith('image')) {
          const file = item.getAsFile()

          if (file) {
            const loaded = loadFiles([file], editor.value, {
              attachNonInlineFiles: false,
            })

            if (loaded) {
              event.preventDefault()
              return true
            }
          }
        } else {
          return false
        }
      }

      return false
    },
    handleDOMEvents: {
      dragenter: refusesFileDrag,
      dragover: refusesFileDrag,
    },
    handleDrop(view, event) {
      // Uploading the file of a dragged image would leave the original in place.
      if (isDragFromEditor(view, event)) return false

      if (!hasImageExtension.value) return

      const position = getDropPosition(view, event)

      if (isReduced) return dropFilesInstead(event, editor.value, position)

      const loaded = loadFiles(event.dataTransfer?.files || null, editor.value, {
        attachNonInlineFiles: true,
        position,
      })
      if (loaded) {
        event.preventDefault()
        return true
      }
      return false
    },
  },
  editable: props.context.disabled !== true,
  content:
    currentValue.value && contentType.value === 'text/html'
      ? toEditorHtml(currentValue.value)
      : currentValue.value,
  onUpdate({ editor }) {
    if (!applyingSignature) userHasEditedContent = true

    const value = getEditorContent(editor as Editor, contentType.value)
    props.context.node.input(value)

    if (!VITE_TEST_MODE) return
    editorValue.value = value
  },
  onFocus() {
    showActionBar.value = true

    if (!isInlineMode.value) return

    isEditing.value = true
  },
  onBlur() {
    props.context.handlers.blur()
  },
})

if (VITE_TEST_MODE) {
  watch(
    () => [props.context.id, editorValue.value],
    ([id, value]) => {
      editor.value?.setOptions({
        editorProps: {
          attributes: {
            role: 'textbox',
            'aria-labelledby': `label-${id}`,
            'aria-multiline': 'true',
            name: props.context.node.name,
            id,
            class: props.context.classes.input,
            'data-value': value,
            'data-form-id': props.context.formId,
          },
        },
      })
    },
  )
}
watch(
  () => props.context.disabled,
  (disabled) => {
    editor.value?.setEditable(!disabled, false)
    if (disabled && showActionBar.value) {
      showActionBar.value = false
    }
  },
)

const { addSignature, removeSignature, reconcileSignature } = useSignatureHandling(editor)

// Signature handling is engaged statically per editor usage: the field schema either
//   declares the signatureEnabled prop (ticket article body) or the usage has no
//   signature semantics at all (profile notes, KB, admin) - then nothing is wired up.
const signatureHandlingEngaged = props.context.signatureEnabled !== undefined

const signatureTarget = computed(
  () => (props.context.signatureEnabled && props.context.signature) || null,
)

const syncSignature = (resetCursor = false) => {
  if (!signatureHandlingEngaged) return

  // The reconcile dispatches its transactions synchronously.
  applyingSignature = true
  try {
    reconcileSignature(signatureTarget.value, { resetCursor })
  } finally {
    applyingSignature = false
  }
}

if (signatureHandlingEngaged) {
  // React to a late arriving signature (form updater response) and to article type or
  //   group changes. Content writes and mount are handled at their own call sites.
  //   On an untouched document the apply belongs to the form opening (e.g. the article
  //   type flips to email after the reply quote was written) - reset the cursor then.
  watch(signatureTarget, () => syncSignature(!userHasEditedContent), { flush: 'post' })
}

const setEditorContent = (
  content: string | undefined,
  contentType: EditorContentType,
  emitUpdate?: boolean,
) => {
  if (!editor.value || content === undefined) return

  editor.value.commands.setContent(contentType === 'text/html' ? toEditorHtml(content) : content, {
    emitUpdate,
  })
}

// tiptap creates the editor only on mount, a value written before is applied then.
let contentWrittenBeforeMount: string | undefined

// Set the new editor content, when the value was changed from outside (e.g. form schema update).
const updateValueKey = props.context.node.on('input', ({ payload: newContent }) => {
  if (!editor.value) {
    contentWrittenBeforeMount = newContent
    return
  }

  const currentContent = getEditorContent(editor.value, contentType.value)

  // Skip the update if the value is identical.
  if (newContent === currentContent) return

  setEditorContent(newContent, contentType.value, true)

  // An external content write replaces the whole document and thereby destroys any
  //   applied signature - reconcile it afterwards (e.g. reply/forward quote writes).
  //   It also resets the edit tracking: the document is a fresh setup again.
  userHasEditedContent = false
  syncSignature(true)
})

// Convert the current editor content, if the content type changed from outside (e.g. form schema update).
const updateContentTypeKey = props.context.node.on(
  'prop:contentType',
  ({ payload: newContentType }) => {
    if (!editor.value) return

    const newContent = getEditorContent(editor.value, newContentType)

    setEditorContent(newContent, newContentType, true)
  },
)

const resetKey = props.context.node.on('reset', () => forgetInlineImages(props.context.formId))

onUnmounted(() => {
  props.context.node.off(updateValueKey)
  props.context.node.off(updateContentTypeKey)
  props.context.node.off(resetKey)
})

const focusView = () => {
  editor.value?.view.focus()

  testFlags.set(`${props.context.formId}.${props.context.node.name}.editor.focused`)
}

const focusEditor = () => {
  // tiptap moves the editor into the page a moment after it is mounted, and it takes no focus before.
  if (editor.value && !editor.value.view.dom.isConnected) {
    requestAnimationFrame(focusView)
    return
  }

  focusView()
}

// focus editor when clicked on its label
useEventListener('click', (e) => {
  const label = document.querySelector(`label[for="${props.context.id}"]`)
  if (label === e.target) focusEditor()
})

const characters = computed(() => {
  if (isPlainText.value) {
    return currentValue.value?.length || 0
  }
  if (!editor.value) return 0

  // ⚠️ Keep in mind for htmlExtension we count characters based on the serialized HTML, not text content as CharacterCount does.
  // It is opauce to the user that the counts differs from the input
  // f.e.g. <b>bold</b> is 13 characters, but user would expect 4 characters.
  return editor.value.storage.characterCount.characters({
    node: editor.value.state.doc,
  })
})

const editorCustomContext = {
  _loaded: true,
  getEditorValue: (type: EditorContentType) => {
    if (!editor.value) return ''

    return getEditorContent(editor.value, type)
  },
  addSignature,
  removeSignature,
  takeContentWithImagesOnTheirWay: () =>
    editor.value ? takeContentWithImagesOnTheirWay(editor.value)?.then(htmlAsContent) : undefined,
  focus: focusEditor,
  // Set either way, to replace the queued variant the wrapper offers until the editor is loaded.
  insertKnowledgeBaseAnswer: editorExtensions.value.some(
    ({ name }) => name === knowledgeBaseMentionExtensionName,
  )
    ? (translationId: ID) => {
        editor.value?.commands.insertKnowledgeBaseAnswer(translationId)
      }
    : undefined,
}

// The editor cannot take the focus before it is mounted, so until then the wrapper keeps queueing it.
// eslint-disable-next-line vue/no-mutating-props
Object.assign(props.context, { ...editorCustomContext, focus: props.context.focus })

onMounted(() => {
  const onLoad = props.context.onLoad as ((context: FieldEditorContext) => void)[]
  onLoad.forEach((fn) => fn(editorCustomContext))
  onLoad.length = 0

  // eslint-disable-next-line vue/no-mutating-props
  props.context.focus = focusEditor

  if (contentWrittenBeforeMount !== undefined) {
    setEditorContent(contentWrittenBeforeMount, contentType.value, true)
    contentWrittenBeforeMount = undefined
    userHasEditedContent = false
  }

  // The editor may mount after the article form is already set up (async import,
  //   late dialog rendering) - reconcile the signature it may have missed (#804).
  syncSignature(true)

  editor.value?.on('inline-images-replaced', () => {
    if (!editor.value) return

    props.context.node.input(getEditorContent(editor.value, contentType.value))
  })

  if (VITE_TEST_MODE) {
    testFlags.set(`${props.context.formId}.${props.context.node.name}.editor.ready`)

    if (!('editors' in globalThis)) Object.defineProperty(globalThis, 'editors', { value: {} })
    Object.defineProperty(Reflect.get(globalThis, 'editors'), props.context.node.name, {
      value: editor.value,
      configurable: true,
    })
  }
})

const classes = getFieldEditorClasses()

const buttonGroup = getButtonGroup()

watch(isEditing, (editing) => {
  if (!isInlineMode.value && editing) return

  // augmenting type mess up the entire type interface
  // @ts-expect-error @ts-ignore
  editor.value?.storage?.characterCount?.clearWarnings?.()
})

const isDropZoneRevealed = ref(false)

const isFileDragged = ref(false)

const editorContentComponent = useTemplateRef('editorContent')

// Only over the editable element does a drop have a position; the footer below it takes none.
const { isOver: isFileOverEditor, isRefused: isFileRefusedByEditor } = useFileDragOverElement(
  () => (isDropZone.value ? (editorContentComponent.value?.$el as HTMLElement | undefined) : null),
  { accepts: (event) => !editor.value || !refusesFileDrag(editor.value.view, event) },
)

const reclaimEditorFocus = (event: MouseEvent) => {
  // Place cursor at end when clicking the wrapper directly (not editor content).
  // Should be true only for inline mode, when button group is not sticky.
  if ((event.target as HTMLElement).getAttribute('data-field') === 'wrapper')
    editor.value?.commands.focus('end')
}
</script>

<template>
  <!-- TODO: questionable usability - it moves, when new line is added -->
  <!-- eslint-disable vuejs-accessibility/no-static-element-interactions -->
  <div
    ref="wrapper"
    :role="isInlineMode ? 'button' : undefined"
    tabindex="-1"
    class="relative flex flex-col"
    :class="[
      containerInlineDesktopClasses,
      {
        'show-action-bar': isEditing,
      },
    ]"
    @click="onWrapperClick"
    @keydown.space="onWrapperClick"
  >
    <!-- Check if SR label is present on FormKit level labelSrOnly must be true -->
    <CommonLabel
      v-if="context.labelSrOnly && context.label && isInlineMode && !isEditing"
      class="absolute top-4 ltr:left-1 rtl:right-1"
      :class="labelInlineDesktopClasses"
      size="small"
    >
      {{ context.label }}
    </CommonLabel>

    <!-- We don't need to make thi div a11y, since it affects only no SR users.    -->
    <!-- eslint-disable-next-line vuejs-accessibility/click-events-have-key-events   -->
    <div
      class="relative"
      :class="[
        classes.input.container,
        wrapperInlineDesktopClasses,
        {
          // No action bar above it to fit the outline to.
          'rounded-t-lg': isReduced,
          // The focus and hover outline would run along the dashed one of the drop zone, and offer
          //   the editor to a file it refuses.
          'outline-none!': isDropZoneRevealed || isFileDragged,
          // ProseMirror's drop cursor listens to the drag itself, also to one the editor refuses.
          '[&_.prosemirror-dropcursor-block]:hidden [&_.prosemirror-dropcursor-inline]:hidden':
            isFileRefusedByEditor,
        },
      ]"
      data-field="wrapper"
      @click="reclaimEditorFocus"
    >
      <EditorContent
        ref="editorContent"
        class="cursor-text text-base"
        data-test-id="field-editor"
        :editor="editor"
        :style="inputInlineDesktopTextStyles"
      />

      <FieldEditorFooter
        v-if="context.meta?.footer && !context.meta.footer.disabled && editor"
        :class="classes.input.footer"
        :footer="context.meta.footer"
        :characters="characters"
      />

      <!-- BUTTON group is only implemented in DESKTOP -->
      <!-- Over the bottom padding of the editable element, right below the text, inset by its padding. -->
      <component
        :is="buttonGroup"
        v-if="isInlineMode && buttonGroup"
        class="sticky bottom-0 float-right mx-1.5 -mt-1 mb-1"
        :class="{ invisible: !isEditing }"
        :submit-disabled="isSubmitting"
        :cancel-disabled="isSubmitting"
        @click.stop
        @cancel="handleCancel"
        @submit="handleChange"
      />

      <component
        :is="dropZoneComponent"
        v-if="isDropZone"
        variant="outline"
        :accept="imageTypes"
        :active="isFileOverEditor"
        @reveal="isDropZoneRevealed = $event"
        @file-drag="isFileDragged = $event"
      />
    </div>

    <!-- Without formatting there is nothing for the action bar to offer. -->
    <component
      :is="actionBarComponent"
      v-if="!isReduced"
      :class="{
        invisible: isInlineMode && !isEditing,
      }"
      :editor="editor"
      :content-type="contentType"
      :visible="showActionBar"
      :disabled-extensions="disabledExtensions"
      :form-context="reactiveContext"
      :is-editing="isEditing"
      :is-inline-mode="isInlineMode"
      @hide="showActionBar = false"
      @blur="focusEditor"
    />
  </div>
</template>

<style>
.tiptap {
  table {
    .selectedCell::after {
      z-index: 2;
      position: absolute;
      content: '';
      left: 0;
      right: 0;
      top: 0;
      bottom: 0;
      background: rgba(200, 200, 255, 0.4);
      pointer-events: none;
    }

    .column-resize-handle {
      position: absolute;
      right: -2px;
      top: 0;
      bottom: -2px;
      width: 4px;
      background-color: #adf;
      pointer-events: none;
    }

    p {
      margin: 0;
    }
  }

  /* DESKTOP ONLY CLASS  */
  p.is-editor-empty:first-child::before {
    color: var(--color-gray-100);
    content: attr(data-placeholder);
    float: left;
    height: 0;
    pointer-events: none;
    font-size: var(--text-sm);
  }

  &:focus p.is-editor-empty:first-child::before {
    content: none;
  }
}

[data-theme='dark'] {
  /* DESKTOP ONLY CLASS  */
  p.is-editor-empty:first-child::before {
    color: var(--color-neutral-400);
  }
}

.show-action-bar {
  .tiptap {
    p:first-child::before {
      content: none;
    }
  }
}

.tableWrapper {
  position: relative;
  overflow-x: auto;
  max-width: 100%;
}

.resize-cursor {
  cursor: ew-resize;
  cursor: col-resize;
}
</style>
