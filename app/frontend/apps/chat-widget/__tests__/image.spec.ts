// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { imageElement, jpegQuality, sentSize, shownWidth } from '../image.ts'

describe('images of the visitor', () => {
  it.each([
    [460, 300, 460, 300],
    [461, 300, 461, 300],
    [919, 300, 919, 300],
    [920, 300, 920, 300],
    [921, 300, 920, 300],
    [4000, 3000, 920, 690],
  ])('sends an image %i pixels wide %i pixels wide', (width, height, sentWidth, sentHeight) => {
    expect(sentSize(width, height)).toEqual({ width: sentWidth, height: sentHeight })
  })

  // A canvas without a height has no image to send.
  it('keeps one pixel of the height of an image that is far wider than high', () => {
    expect(sentSize(4000, 2)).toEqual({ width: 920, height: 1 })
  })

  it('does not limit the height', () => {
    expect(sentSize(300, 10_000)).toEqual({ width: 300, height: 10_000 })
  })

  it.each([
    [199, 199, 1],
    [200, 100, 0.9],
    [399, 399, 0.9],
    [599, 10, 0.8],
    [899, 899, 0.7],
    [920, 100, 0.6],
    [100, 920, 0.6],
  ])('encodes %ix%i at the quality of the old widget', (width, height, quality) => {
    expect(jpegQuality(width, height)).toBe(quality)
  })

  it.each([
    [300, false, 300],
    [920, false, 460],
    [300, true, 150],
    [920, true, 230],
  ])(
    'shows an image %i pixels wide on a screen of high density %s at most %i pixels wide',
    (width, highDensity, shown) => {
      expect(shownWidth(width, highDensity)).toBe(shown)
    },
  )

  it('puts the image into the message as data, scaled to the width of the bubble', () => {
    const image = imageElement('data:image/jpeg;base64,AAAA', 920, false)

    expect(image.getAttribute('src')).toBe('data:image/jpeg;base64,AAAA')
    expect(image.style.width).toBe('100%')
    expect(image.style.maxWidth).toBe('460px')
  })
})
