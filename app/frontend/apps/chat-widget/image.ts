// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

// Images are sent at most twice as wide as they are shown, for screens of a high density.
const SHOWN_WIDTH = 460
const SENT_WIDTH = 2 * SHOWN_WIDTH

export const sentSize = (width: number, height: number) => {
  if (width <= SENT_WIDTH) return { width, height }

  return { width: SENT_WIDTH, height: Math.max(1, Math.round((height * SENT_WIDTH) / width)) }
}

// The steps of the old widget.
export const jpegQuality = (width: number, height: number) => {
  if (width < 200 && height < 200) return 1
  if (width < 400 && height < 400) return 0.9
  if (width < 600 && height < 600) return 0.8
  if (width < 900 && height < 900) return 0.7

  return 0.6
}

export const shownWidth = (width: number, highDensity: boolean) =>
  Math.min(width, SHOWN_WIDTH) / (highDensity ? 2 : 1)

const readFile = (file: File) =>
  new Promise<string>((resolve, reject) => {
    const reader = new FileReader()

    reader.onload = () => resolve(reader.result as string)
    reader.onerror = () => reject(reader.error)
    reader.readAsDataURL(file)
  })

const loadImage = (source: string) =>
  new Promise<HTMLImageElement>((resolve, reject) => {
    const image = new Image()

    image.onload = () => resolve(image)
    image.onerror = () => reject(new Error('the image could not be read'))
    image.src = source
  })

// As in the old widget, every image becomes a JPEG: transparency turns black, an animation stops.
export const convertImage = async (file: File) => {
  const image = await loadImage(await readFile(file))
  const { width, height } = sentSize(image.naturalWidth, image.naturalHeight)
  const canvas = document.createElement('canvas')

  canvas.width = width
  canvas.height = height
  canvas.getContext('2d')?.drawImage(image, 0, 0, width, height)

  return { dataUrl: canvas.toDataURL('image/jpeg', jpegQuality(width, height)), width }
}

export const imageElement = (dataUrl: string, width: number, highDensity: boolean) => {
  const image = document.createElement('img')

  image.style.width = '100%'
  image.style.maxWidth = `${shownWidth(width, highDensity)}px`
  image.src = dataUrl

  return image
}
