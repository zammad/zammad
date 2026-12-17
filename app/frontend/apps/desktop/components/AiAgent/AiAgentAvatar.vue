<!-- Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/ -->

<script setup lang="ts">
interface Props {
  size?: 'xs' | 'small'
  // Only while an AI agent is at work: a spinning ring next to a finished result says it is still running.
  withAnimation?: boolean
}

const { size = 'small', withAnimation = false } = defineProps<Props>()
</script>

<template>
  <div
    class="relative isolate shrink-0 rounded-full before:absolute before:inset-0 before:-z-1 before:size-full before:w-full before:rounded-full before:bg-(image:--gradient-ai)"
    :class="[
      size === 'xs' ? 'size-6' : 'size-8',
      {
        'before:animate-spin before:[animation-duration:2s] motion-reduce:before:animate-none':
          withAnimation,
      },
    ]"
  >
    <div
      class="flex h-full items-center justify-center rounded-[inherit] border border-transparent bg-neutral-50 bg-clip-padding dark:bg-gray-500"
    >
      <CommonIcon
        class="text-blue-800"
        :size="size === 'xs' ? 'tiny' : 'base'"
        name="ai-agent"
        :label="__('AI agent')"
      />
    </div>

    <slot />
  </div>
</template>
