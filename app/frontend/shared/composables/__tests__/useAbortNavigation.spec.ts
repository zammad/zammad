// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { describe, it, expect, vi, afterEach, beforeEach, type Mock } from 'vitest'
import { effectScope } from 'vue'

import { confirmLeavingApp, useAbortNavigation } from '../useAbortNavigation.ts'

const waitForVariantConfirmationMock = vi.fn()
let onBeforeRouteUpdateCallback: Mock | undefined
let onBeforeRouteLeaveCallback: Mock | undefined

vi.mock('vue-router', async (importOriginal) => {
  const module = await importOriginal<typeof import('vue-router')>()

  return {
    ...module,
    onBeforeRouteUpdate: vi.fn((callback) => {
      onBeforeRouteUpdateCallback = callback as Mock
    }),
    onBeforeRouteLeave: vi.fn((callback) => {
      onBeforeRouteLeaveCallback = callback as Mock
    }),
  }
})

vi.mock('#shared/composables/useConfirmation.ts', () => ({
  useConfirmation: () => ({
    waitForVariantConfirmation: waitForVariantConfirmationMock,
  }),
}))

describe('useAbortNavigation', () => {
  let confirmCallbackMock: Mock
  let shouldConfirmNavigationMock: Mock
  let scope = effectScope()

  // In a scope, like in a component: the shown pages are forgotten when it is stopped.
  const useGuard = () => {
    scope = effectScope()

    scope.run(() =>
      useAbortNavigation({
        confirmCallback: confirmCallbackMock,
        shouldConfirmNavigation: <() => boolean>shouldConfirmNavigationMock,
      }),
    )
  }

  afterEach(() => scope.stop())

  beforeEach(() => {
    confirmCallbackMock = vi.fn()
    shouldConfirmNavigationMock = vi.fn()
    waitForVariantConfirmationMock.mockReset()
    onBeforeRouteUpdateCallback = undefined
    onBeforeRouteLeaveCallback = undefined
  })

  it('allows navigation if shouldConfirmNavigation returns false', async () => {
    shouldConfirmNavigationMock.mockReturnValue(false)

    useGuard()

    const result = await onBeforeRouteUpdateCallback?.()

    expect(result).toBe(true)
    expect(waitForVariantConfirmationMock).not.toHaveBeenCalled()
    expect(confirmCallbackMock).not.toHaveBeenCalled()
  })

  it('aborts navigation if confirmation is not given', async () => {
    shouldConfirmNavigationMock.mockReturnValue(true)
    waitForVariantConfirmationMock.mockResolvedValue(false)

    useGuard()

    const result = await onBeforeRouteUpdateCallback?.()

    expect(result).toBe(false)
    expect(waitForVariantConfirmationMock).toHaveBeenCalledWith('unsaved')
    expect(confirmCallbackMock).not.toHaveBeenCalled()
  })

  it('confirms navigation if confirmation is given', async () => {
    shouldConfirmNavigationMock.mockReturnValue(true)
    waitForVariantConfirmationMock.mockResolvedValue(true)

    useGuard()

    const result = await onBeforeRouteUpdateCallback?.()

    expect(result).toBe(true)
    expect(waitForVariantConfirmationMock).toHaveBeenCalledWith('unsaved')
    expect(confirmCallbackMock).toHaveBeenCalled()
  })

  it('handles onBeforeRouteLeave similarly to onBeforeRouteUpdate', async () => {
    shouldConfirmNavigationMock.mockReturnValue(true)
    waitForVariantConfirmationMock.mockResolvedValue(true)

    useGuard()

    const result = await onBeforeRouteLeaveCallback?.()

    expect(result).toBe(true)
    expect(waitForVariantConfirmationMock).toHaveBeenCalledWith('unsaved')
    expect(confirmCallbackMock).toHaveBeenCalled()
  })

  describe('when leaving the app', () => {
    it('asks about the unsaved changes of a shown page', async () => {
      shouldConfirmNavigationMock.mockReturnValue(true)
      waitForVariantConfirmationMock.mockResolvedValue(false)

      useGuard()

      expect(await confirmLeavingApp()).toBe(false)
      expect(waitForVariantConfirmationMock).toHaveBeenCalledWith('unsaved')
      expect(confirmCallbackMock).not.toHaveBeenCalled()
    })

    it('discards the changes when the user confirms', async () => {
      shouldConfirmNavigationMock.mockReturnValue(true)
      waitForVariantConfirmationMock.mockResolvedValue(true)

      useGuard()

      expect(await confirmLeavingApp()).toBe(true)
      expect(confirmCallbackMock).toHaveBeenCalled()
    })

    it('forgets a page which is no longer shown', async () => {
      shouldConfirmNavigationMock.mockReturnValue(true)

      useGuard()
      scope.stop()

      expect(await confirmLeavingApp()).toBe(true)
      expect(waitForVariantConfirmationMock).not.toHaveBeenCalled()
    })
  })
})
