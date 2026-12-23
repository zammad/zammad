<!-- Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/ -->

<script setup lang="ts">
import { computed, useTemplateRef } from 'vue'

import { isInlineAttributeEditable } from '#shared/components/EntityAttributes/utils.ts'

import type { EntityAttributeProps } from '../../types.ts'
import type { EntityAttributeRichtext } from './attributeRichtextTypes.ts'
import type { FormKitNode } from '@formkit/core'

const props = defineProps<EntityAttributeProps<EntityAttributeRichtext, string>>()

const nodeElement = useTemplateRef<{ node: FormKitNode }>('input')

const handleReset = () => nodeElement.value?.node.reset()

// A table row keeps to one line: the markup would break it into paragraphs. Line breaks and block
//   elements are separated by spaces, so their words do not run into the text around them.
const plainText = computed(() => {
  if (props.mode !== 'table') return undefined

  const { body } = new DOMParser().parseFromString(props.value || '', 'text/html')

  body.querySelectorAll('br').forEach((element) => element.after(' '))
  body.querySelectorAll('p, div, li, tr, h1, h2, h3, h4, h5, h6, blockquote').forEach((element) => {
    element.before(' ')
    element.after(' ')
  })

  return (body.textContent || '').replace(/\s+/g, ' ').trim()
})

const enableInlineEdit = computed(
  () =>
    props.mode === 'view' && isInlineAttributeEditable(props.attribute.name, props.inlineEditable),
)
</script>

<template>
  <FormKit
    v-if="enableInlineEdit"
    :id="attribute.id"
    ref="input"
    :model-value="value"
    :name="attribute.display"
    :classes="{
      outer: 'w-full',
      inner: 'dark:bg-transparent bg-transparent outline-0!',
      input: 'min-h-8! px-1.5! pt-0! pb-1!',
    }"
    type="editor"
    :meta="{
      footer: {
        maxlength: props.attribute?.dataOption?.maxlength,
        disabled: true,
      },
    }"
    :label-sr-only="true"
    :label="attribute.display"
    :reset="handleReset"
    :inline="true"
    extension-set="basic"
  />
  <template v-else-if="plainText !== undefined">{{ plainText }}</template>
  <!-- eslint-disable vue/no-v-html -->
  <div v-else v-html="value" />
</template>
