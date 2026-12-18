// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import type { FileUploaded } from '#shared/components/Form/fields/FieldFile/types.ts'
import { useApplicationStore } from '#shared/stores/application.ts'

import log from './log.ts'

export type FilePreview = 'image' | 'calendar'

export interface ImageFileData {
  name: string
  type: string
  content: string
}

interface CompressData {
  x?: number | 'auto'
  y?: number | 'auto'
  scale?: number
  type?: string
  quality?: number | 'auto'
}

interface CompressOptions {
  compress?: boolean

  onCompress?(image: HTMLImageElement, type: string): CompressData
}

interface ValidatedFile {
  file: File
  label: string
  maxSize: number
  allowedTypes: string[]
}

export interface AllowedFile {
  label: string
  types: string[]
  size: number
}

const getQuality = (x: number, y: number) => {
  if (x < 200 && y < 200) return 1
  if (x < 400 && y < 400) return 0.9
  if (x < 600 && y < 600) return 0.8
  if (x < 900 && y < 900) return 0.7
  return 0.6
}

export const compressImage = (imageSrc: string, type: string, options?: CompressOptions) => {
  const img = new Image()
  const promise = new Promise<string>((resolve) => {
    img.onload = () => {
      const {
        x: imgX = 'auto',
        y: imgY = 'auto',
        quality = 'auto',
        scale = 1,
        type: mimeType = type,
      } = options?.onCompress?.(img, type) || {}

      const imageWidth = img.width
      const imageHeight = img.height

      log.debug('[Image Service] Image is loaded', {
        imageWidth,
        imageHeight,
      })

      let x = imgX
      let y = imgY

      if (y === 'auto' && x === 'auto') {
        x = imageWidth
        y = imageHeight
      }

      // set max x/y
      if (x !== 'auto' && x > imageWidth) x = imageWidth

      if (y !== 'auto' && y > imageHeight) y = imageHeight

      // get auto dimensions
      if (y === 'auto') {
        const factor = imageWidth / (x as number)
        y = imageHeight / factor
      }

      if (x === 'auto') {
        const factor = imageHeight / y
        x = imageWidth / factor
      }

      const canvas = document.createElement('canvas')

      if (
        (x < imageWidth && x * scale < imageWidth) ||
        (y < imageHeight && y * scale < imageHeight)
      ) {
        x *= scale
        y *= scale

        // set dimensions
        canvas.width = x
        canvas.height = y

        // draw image on canvas and set image dimensions
        const context = canvas.getContext('2d') as CanvasRenderingContext2D
        context.drawImage(img, 0, 0, x, y)
      } else {
        canvas.width = imageWidth
        canvas.height = imageHeight

        const context = canvas.getContext('2d') as CanvasRenderingContext2D
        context.drawImage(img, 0, 0, imageWidth, imageHeight)
      }

      const qualityValue = quality === 'auto' ? getQuality(imageWidth, imageHeight) : quality

      try {
        const base64 = canvas.toDataURL(mimeType, qualityValue)
        log.debug('[Image Service] Image is compressed', {
          quality: qualityValue,
          type: mimeType,
          x,
          y,
          size: `${(base64.length * 0.75) / 1024 / 1024} Mb`,
        })
        resolve(base64)
      } catch (e) {
        log.debug('[Image Service] Failed to compress an image', e)
        resolve(imageSrc)
      }
    }
    img.onerror = () => resolve(imageSrc)
  })
  img.src = imageSrc
  return promise
}

export const blobToBase64 = async (blob: Blob) =>
  new Promise<string>((resolve, reject) => {
    const reader = new FileReader()
    reader.onload = () => resolve(reader.result as string)
    reader.onerror = () => reject(reader.error)
    reader.readAsDataURL(blob)
  })

export const dataURLToBlob = (dataURL: string) => {
  const byteString = window.atob(dataURL.split(',')[1])
  const mimeString = dataURL.split(',')[0].split(':')[1].split(';')[0]

  // Create Uint8Array directly from the byteString
  const ia = Uint8Array.from(byteString, (c) => c.charCodeAt(0))

  return new Blob([ia], { type: mimeString })
}

/**
 * Splits a file name into its base and its extension, so a truncated name can keep the
 *   extension visible ("very-long-repor….pdf" instead of "very-long-report-2024-fi…").
 */
export const splitFileName = (fileName: string) => {
  const name = fileName.trim() || 'file'
  const lastDot = name.lastIndexOf('.')

  // No extension if:
  // - no dot in filename (README)
  // - dot is first character → hidden file (.gitignore)
  if (lastDot <= 0) {
    return { base: name, ext: '' }
  }

  return {
    base: name.slice(0, lastDot),
    ext: name.slice(lastDot),
  }
}

export const convertFileList = async (
  filesList: Maybe<FileList | File[]>,
  options: CompressOptions = {},
): Promise<ImageFileData[]> => {
  const files = Array.from(filesList || [])

  const promises = files.map(async (file) => {
    let { name, type } = file
    let base64 = await blobToBase64(file)

    if (options?.compress && (type == 'image/jpeg' || type == 'image/png')) {
      base64 = await compressImage(base64, type, options)

      // The compression may store the image in another format, e.g. a PNG as JPEG.
      const compressedType = base64.match(/^data:([^;,]+)/)?.[1]
      if (compressedType && compressedType !== type) {
        type = compressedType
        name = `${splitFileName(name).base}.${compressedType === 'image/jpeg' ? 'jpg' : compressedType.split('/')[1]}`
      }
    }

    return {
      name,
      type,
      content: base64,
    }
  })

  const readFiles = await Promise.all(promises)

  return readFiles.filter((file) => file.content)
}

export const canDownloadFile = (type?: Maybe<string>) => {
  return Boolean(type && type !== 'text/html')
}

export const allowedImageTypes = () => {
  const allowedImageTypes = ['image/png', 'image/jpg', 'image/jpeg', 'image/gif', 'image/webp']

  // Filter allowed image types based on Rails config for allowed inline content types.
  //   This ensures that only the image types that are allowed to be displayed inline in Rails are considered
  //   previewable in the frontend.
  const allowedInlineTypes =
    useApplicationStore().config['active_storage.content_types_allowed_inline'] || []

  return allowedImageTypes.filter((type) => allowedInlineTypes.includes(type))
}

/**
 * The types of the files a drag carries. Until the drop, the browser tells only the kind and type
 *   of each item, not the files; the type comes from the extension and is empty when unknown.
 */
export const getDraggedFileTypes = (dataTransfer: DataTransfer | null | undefined) =>
  Array.from(dataTransfer?.items || [])
    .filter((item) => item.kind === 'file')
    .map((item) => item.type)

// A browser that names no file of the drag leaves the decision to the drop.
export const canDropFileTypes = (draggedTypes: readonly string[], acceptedTypes: string[]) =>
  !draggedTypes.length || draggedTypes.some((type) => acceptedTypes.includes(type))

export const allowedImageTypesString = () => {
  return allowedImageTypes().join(',')
}

/** The formats of image MIME types as shown to the user, e.g. `PNG, JPEG, SVG`. */
export const humanizeImageTypes = (types: string[]) =>
  types.map((type) => type.replace(/^image\/|\+xml$/g, '').toUpperCase()).join(', ')

export const sanitizedContentType = (type?: Maybe<string>) =>
  type?.replace(/^(.+?\/.+?)(\b|\s).+?$/, '$1')

export const canPreviewFile = (type?: Maybe<string>): FilePreview | false => {
  if (!type) return false

  const contentType = sanitizedContentType(type)
  if (!contentType) return false

  if (allowedImageTypes().includes(contentType)) return 'image'
  if (contentType === 'text/calendar') return 'calendar'

  return false
}

export const convertFilesToAttachmentInput = (formId: string, attachments?: FileUploaded[]) => {
  const files = attachments?.map((file) => ({
    name: file.name,
    type: file.type,
  }))
  if (!files || !files.length) return null
  return {
    files,
    formId,
  }
}

/**
 * @param file - file Size is in bytes
 * @param allowedSize - allowed size in bytes
 * * */
export const validateFileSizeLimit = (file: File, allowedSize: number) => {
  return file.size <= allowedSize
}

export const validateFileSizes = (files: File[], allowedFiles: AllowedFile[]) => {
  const failedFiles: Omit<ValidatedFile, 'allowedTypes'>[] = []
  files.forEach((file) => {
    allowedFiles.forEach((allowedFile) => {
      if (!allowedFile.types.includes(file.type)) return
      if (!validateFileSizeLimit(file, allowedFile.size))
        failedFiles.push({
          file,
          label: allowedFile.label,
          maxSize: allowedFile.size,
        })
    })
  })
  return failedFiles
}

/**
 * Whether a file matches the value of an `accept` attribute: MIME types, `type/*` wildcards and
 *   `.ext` extensions, separated by commas. An empty value accepts any file.
 */
export const isFileTypeAccepted = (file: Pick<File, 'name' | 'type'>, accept?: Maybe<string>) => {
  if (!accept?.trim()) return true

  const fileName = file.name.toLowerCase()
  const fileType = file.type.toLowerCase()

  return accept.split(',').some((entry) => {
    const token = entry.trim().toLowerCase()

    if (!token) return false
    if (token.startsWith('.')) return fileName.endsWith(token)
    if (token.endsWith('/*')) return fileType.startsWith(token.slice(0, -1))

    return fileType === token
  })
}

/**
 * @return {string} - A string of acceptable file types for input element.
 * * */
export const getAcceptableFileTypesString = (allowedFiles: AllowedFile[]): string => {
  const result: Set<string> = new Set([])
  allowedFiles.forEach((file) => {
    file.types.forEach((type) => {
      result.add(type)
    })
  })
  return Array.from(result).join(', ')
}

/**
 * @param size file size in bytes
 ** */
export const humanizeFileSize = (size: number) => {
  if (size > 1024 * 1024 * 1024) {
    return `${Math.round((size * 10) / (1024 * 1024)) / 10} MB`
  }
  if (size > 1024) {
    return `${Math.round(size / 1024)} KB`
  }
  return `${size} Bytes`
}
