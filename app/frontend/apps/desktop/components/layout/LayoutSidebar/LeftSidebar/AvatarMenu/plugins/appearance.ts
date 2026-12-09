// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import AvatarMenuAppearanceItem from '../AvatarMenuAppearanceItem.vue'

import type { AvatarMenuPlugin } from './index.ts'

export default <AvatarMenuPlugin>{
  key: 'appearance',
  label: __('Appearance'),
  icon: 'brightness-alt-high',
  noCloseOnClick: true,
  order: 100,
  component: AvatarMenuAppearanceItem,
  keyboardShortcut: 'toggle-dark-mode',
  permission: 'user_preferences.appearance',
}
