<!-- Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/ -->

<script setup lang="ts">
import { computed, toRefs, useSlots } from 'vue'

import type { ObjectLike } from '#shared/types/utils.ts'

import type { CommonPopoverInstance } from '#desktop/components/CommonPopover/types.ts'
import { usePopoverMenu } from '#desktop/components/CommonPopoverMenu/usePopoverMenu.ts'

import CommonPopoverMenuItem from './CommonPopoverMenuItem.vue'

import type { MenuItem, Variant } from './types'

export interface Props {
  popover: CommonPopoverInstance | undefined
  headerLabel?: string
  items?: MenuItem[]
  entity?: ObjectLike
}

const props = defineProps<Props>()

const emit = defineEmits<{
  'click-item': [MenuItem, MouseEvent]
}>()

const { items, entity } = toRefs(props)

// If no explicit items prop is provided, inject from a parent provider (e.g., CommonActionMenu)
// Otherwise, create an independent instance for this component
const { filteredMenuItems } = usePopoverMenu(items, entity, {
  injects: !items.value?.length,
})

const slots = useSlots()

const showHeaderLabel = computed(() => {
  if (!filteredMenuItems.value && !slots.default) return false

  return slots.header || props.headerLabel
})

const isDisabled = (item: MenuItem) => Boolean(item.disabled?.(props.entity))

const onClickItem = (event: MouseEvent, item: MenuItem) => {
  if (isDisabled(item)) {
    event.preventDefault()
    return
  }

  if (item.onClick) {
    event.preventDefault()
    item.onClick(props.entity)
  }

  if (!item.noCloseOnClick) {
    props.popover?.closePopover()
  }

  emit('click-item', item, event)
}

const getLabelClass = (item: MenuItem) =>
  isDisabled(item) ? 'text-stone-200! dark:text-neutral-500!' : undefined

const getIconClass = (item: MenuItem) =>
  isDisabled(item) ? 'text-stone-200 dark:text-neutral-500' : item.iconClass

const getHoverFocusStyles = (variant?: Variant) => {
  if (variant === 'secondary')
    return 'hover:bg-blue-500 active:bg-blue-600 dark:hover:bg-blue-950 dark:active:bg-blue-900'

  if (variant === 'danger')
    return 'hover:bg-pink-100 active:bg-red-400 active:**:text-white! dark:active:bg-red-600! dark:hover:bg-red-900'

  return 'hover:bg-blue-600 dark:hover:bg-blue-900 active:bg-blue-800! active:**:text-white!'
}
</script>

<template>
  <section class="flex max-w-64 min-w-58 flex-col gap-0.5">
    <div v-if="showHeaderLabel" role="heading" aria-level="2" class="px-2 py-1.5">
      <slot name="header">
        <CommonLabel class="line-clamp-1 cursor-default text-muted!" size="small">
          {{ i18n.t(headerLabel) }}
        </CommonLabel>
      </slot>
    </div>

    <slot>
      <ul role="menu" v-bind="$attrs" class="flex w-full flex-col">
        <template v-if="filteredMenuItems?.length">
          <template v-for="(item, index) in filteredMenuItems" :key="item.key">
            <li
              v-if="'array' in item"
              class="group flex flex-col overflow-clip pt-2.5 last:rounded-b-[11px] nth-[n+2]:border-t nth-[n+2]:border-neutral-100 nth-[n+2]:dark:border-gray-900"
              role="group"
              :aria-labelledby="`popover-menu-group-${item.key}`"
            >
              <CommonLabel
                :id="`popover-menu-group-${item.key}`"
                size="small"
                class="line-clamp-1 px-2 text-muted!"
                role="heading"
                aria-level="3"
                >{{ $t(item.groupLabel) }}</CommonLabel
              >
              <template v-for="subItem in item.array" :key="subItem.key">
                <slot :name="`item-${subItem.key}`" v-bind="subItem">
                  <component
                    :is="subItem.component || CommonPopoverMenuItem"
                    v-tooltip.supportive="
                      isDisabled(subItem) ? $t(subItem.disabledText) : undefined
                    "
                    role="menuitem"
                    class="flex grow p-2.5"
                    :class="[
                      isDisabled(subItem) ? undefined : getHoverFocusStyles(subItem.variant),
                      {
                        'first:rounded-t-[11px]': index === 0 && !item.groupLabel,
                        'last:rounded-b-[11px]': index === filteredMenuItems?.length - 1,
                        'cursor-default!': isDisabled(subItem),
                      },
                    ]"
                    :aria-disabled="isDisabled(subItem) || undefined"
                    :label="subItem.label"
                    :variant="subItem.variant"
                    :link="subItem.link"
                    :link-external="subItem.linkExternal"
                    :open-in-new-tab="subItem.openInNewTab"
                    :icon="subItem.icon"
                    :icon-class="getIconClass(subItem)"
                    :label-class="getLabelClass(subItem)"
                    :label-placeholder="subItem.labelPlaceholder"
                    :keyboard-shortcut="subItem.keyboardShortcut"
                    @click="onClickItem($event, subItem)"
                  />
                  <slot :name="`itemRight-${subItem.key}`" v-bind="subItem" />
                </slot>
              </template>
            </li>
            <li
              v-else
              role="menuitem"
              class="group flex items-center justify-between last:rounded-b-[11px]"
              :class="[
                {
                  'first:rounded-t-[11px]': !showHeaderLabel,
                  'border-t border-neutral-100 dark:border-gray-900': item.separatorTop,
                },
                isDisabled(item) ? undefined : getHoverFocusStyles(item.variant),
              ]"
            >
              <slot :name="`item-${item.key}`" v-bind="item">
                <component
                  :is="item.component || CommonPopoverMenuItem"
                  v-tooltip.supportive="isDisabled(item) ? $t(item.disabledText) : undefined"
                  class="flex grow p-2.5 focus-visible-app-default focus-visible:-outline-offset-1!"
                  :class="{
                    'rounded-t-[11px]!': index === 0 && !showHeaderLabel,
                    'rounded-b-[11px]!': index === filteredMenuItems?.length - 1,
                    'cursor-default!': isDisabled(item),
                  }"
                  :aria-disabled="isDisabled(item) || undefined"
                  :label="item.label"
                  :variant="item.variant"
                  :link="item.link"
                  :link-external="item.linkExternal"
                  :open-in-new-tab="item.openInNewTab"
                  :icon="item.icon"
                  :icon-class="getIconClass(item)"
                  :label-class="getLabelClass(item)"
                  :label-placeholder="item.labelPlaceholder"
                  :keyboard-shortcut="item.keyboardShortcut"
                  @click="onClickItem($event, item)"
                />
                <slot :name="`itemRight-${item.key}`" v-bind="item" />
              </slot>
            </li>
            <slot :item="item" name="trailing-item" />
          </template>
        </template>
        <li v-else>
          <CommonLabel class="p-2">{{ $t('No items available') }}</CommonLabel>
        </li>
      </ul>
    </slot>
  </section>
</template>
