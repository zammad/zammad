// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { mockApplicationConfig } from '#tests/support/mock-applicationConfig.ts'

import {
  getAcceptableFileTypesString,
  humanizeFileSize,
  validateFileSizes,
  type AllowedFile,
  sanitizedContentType,
  canPreviewFile,
  allowedImageTypes,
  convertFileList,
  humanizeImageTypes,
  isFileTypeAccepted,
  getDraggedFileTypes,
  canDropFileTypes,
} from '#shared/utils/files.ts'

describe('files utility', () => {
  describe('isFileTypeAccepted', () => {
    const pdf = { name: 'Report.PDF', type: 'application/pdf' }

    it('accepts any file without an accept value', () => {
      expect(isFileTypeAccepted(pdf, undefined)).toBe(true)
      expect(isFileTypeAccepted(pdf, ' ')).toBe(true)
    })

    it('matches MIME types, also after a space', () => {
      expect(isFileTypeAccepted(pdf, 'text/plain, application/pdf')).toBe(true)
      expect(isFileTypeAccepted(pdf, 'text/plain, image/png')).toBe(false)
    })

    it('matches wildcard MIME types', () => {
      expect(isFileTypeAccepted({ name: 'a.png', type: 'image/png' }, 'image/*')).toBe(true)
      expect(isFileTypeAccepted(pdf, 'image/*')).toBe(false)
    })

    it('matches file extensions regardless of case', () => {
      expect(isFileTypeAccepted(pdf, '.pdf')).toBe(true)
      expect(isFileTypeAccepted(pdf, '.doc,.txt')).toBe(false)
    })
  })

  describe('getAcceptableFileTypesString', () => {
    it('returns a string of acceptable file types for native input', () => {
      const allowedFiles: AllowedFile[] = [
        { label: 'Image', types: ['image/jpeg', 'image/png'], size: 5000000 },
        { label: 'Document', types: ['application/pdf'], size: 10000000 },
      ]

      const result = getAcceptableFileTypesString(allowedFiles)
      expect(result).toBe('image/jpeg, image/png, application/pdf')
    })

    it('returns an empty string when no file types are allowed', () => {
      const allowedFiles: AllowedFile[] = []
      const result = getAcceptableFileTypesString(allowedFiles)
      expect(result).toBe('')
    })
  })

  describe('humanizeFileSize', () => {
    it('returns file size in MB when size is more than 1GB', () => {
      const size = 1024 * 1024 * 1024 * 1.5 // 1.5GB
      const result = humanizeFileSize(size)
      expect(result).toBe('1536 MB')
    })

    it('returns file size in KB when size is more than 1MB and less than 1GB', () => {
      const size = 1024 * 1024 * 0.5 // 0.5MB
      const result = humanizeFileSize(size)
      expect(result).toBe('512 KB')
    })

    it('returns file size in Bytes when size is less than 1MB', () => {
      const size = 1024 * 0.5 // 0.5KB
      const result = humanizeFileSize(size)
      expect(result).toBe('512 Bytes')
    })
  })

  describe('validateFileSizes', () => {
    it('returns an empty array when all files are within the allowed size', () => {
      const file1 = new File(['content'], 'file1.txt', { type: 'text/plain' })
      const file2 = new File(['content'], 'file2.txt', { type: 'text/plain' })
      const files: File[] = [file1, file2]

      const allowedFiles: AllowedFile[] = [{ label: 'Text', types: ['text/plain'], size: 5000000 }]

      const result = validateFileSizes(files, allowedFiles)

      expect(result).toEqual([])
    })

    it('returns an array of failed files when some files exceed the allowed size', () => {
      // :TODO let's add createFile util
      const file1 = new File(['content'], 'file1.txt', { type: 'text/plain' })
      Object.defineProperty(file1, 'size', { value: 6000000 })
      const file2 = new File(['content'], 'file1.jpeg', { type: 'image/jpeg' })
      Object.defineProperty(file2, 'size', { value: 6000000 })
      const file3 = new File(['content'], 'file1.jpeg', { type: 'image/jpeg' })
      Object.defineProperty(file3, 'size', { value: 4000000 })

      const files = [file1, file2, file3]
      const allowedFiles: AllowedFile[] = [
        { label: 'Text', types: ['text/plain'], size: 5000000 },
        { label: 'Image', types: ['image/jpeg'], size: 5000000 },
      ]

      const result = validateFileSizes(files, allowedFiles)

      expect(result).toEqual([
        { file: file1, label: 'Text', maxSize: 5000000 },
        { file: file2, label: 'Image', maxSize: 5000000 },
      ])
    })
  })

  describe('sanitizedContentType', () => {
    it('returns the sanitized content type without parameters', () => {
      const type = 'image/jpeg; charset=UTF-8'
      const result = sanitizedContentType(type)
      expect(result).toBe('image/jpeg')
    })

    it('returns the original content type if no parameters are present', () => {
      const type = 'application/pdf'
      const result = sanitizedContentType(type)
      expect(result).toBe('application/pdf')
    })

    it('returns undefined when input is undefined', () => {
      const result = sanitizedContentType(undefined)
      expect(result).toBeUndefined()
    })
  })

  describe('canPreviewFile', () => {
    beforeEach(() => {
      mockApplicationConfig({
        'active_storage.content_types_allowed_inline': [
          'image/webp',
          'image/avif',
          'image/png',
          'image/gif',
          'image/jpeg',
          'image/tiff',
          'image/bmp',
          'image/vnd.adobe.photoshop',
          'image/vnd.microsoft.icon',
          'image/jpg',
        ],
      })
    })

    it('returns "image" for allowed image type', () => {
      const type = 'image/png'
      const result = canPreviewFile(type)
      expect(result).toBe('image')
    })

    it('returns "calendar" for allowed calendar type', () => {
      const type = 'text/calendar; charset=UTF-8'
      const result = canPreviewFile(type)
      expect(result).toBe('calendar')
    })

    it('returns false for disallowed file type', () => {
      const type = 'application/octet-stream'
      const result = canPreviewFile(type)
      expect(result).toBe(false)
    })
  })

  describe('getDraggedFileTypes', () => {
    // jsdom has no `DataTransfer`.
    const dragOf = (...items: { kind: string; type: string }[]) =>
      ({ items }) as unknown as DataTransfer

    it('names the types of the dragged files only', () => {
      expect(
        getDraggedFileTypes(
          dragOf(
            { kind: 'file', type: 'image/png' },
            { kind: 'string', type: 'text/html' },
            { kind: 'file', type: '' },
          ),
        ),
      ).toEqual(['image/png', ''])
    })

    it('names nothing without a drag', () => {
      expect(getDraggedFileTypes(null)).toEqual([])
    })
  })

  describe('canDropFileTypes', () => {
    const images = ['image/png', 'image/jpeg']

    it.each([
      ['an accepted file', ['image/png'], true],
      ['an accepted file among others', ['text/plain', 'image/jpeg'], true],
      ['no accepted file', ['text/plain'], false],
      ['a file of unknown type', [''], false],
      ['no file named', [], true],
    ])('decides on a drag with %s', (_, draggedTypes, expected) => {
      expect(canDropFileTypes(draggedTypes, images)).toBe(expected)
    })
  })

  describe('allowedImageTypes', () => {
    beforeEach(() => {
      mockApplicationConfig({
        'active_storage.content_types_allowed_inline': [
          'image/webp',
          'image/avif',
          'image/png',
          'image/gif',
          'image/jpeg',
          'image/tiff',
          'image/bmp',
          'image/vnd.adobe.photoshop',
          'image/vnd.microsoft.icon',
          'image/jpg',
        ],
      })
    })

    it.each(['image/png', 'image/jpg', 'image/jpeg', 'image/gif', 'image/webp'])(
      'includes %s in the list',
      (contentType) => {
        const result = allowedImageTypes()
        expect(result).toContain(contentType)
      },
    )

    it('does not include non-inline types', () => {
      mockApplicationConfig({
        'active_storage.content_types_allowed_inline': [
          'image/webp',
          'image/png',
          'image/jpeg',
          'image/jpg',
        ],
      })

      const result = allowedImageTypes()
      expect(result).not.toContain('image/gif')
    })

    it('returns empty list if there are no configured inline types', () => {
      mockApplicationConfig({
        'active_storage.content_types_allowed_inline': [],
      })

      const result = allowedImageTypes()
      expect(result).toHaveLength(0)
    })
  })

  describe('humanizeImageTypes', () => {
    it('lists the formats without the MIME type parts around them', () => {
      expect(humanizeImageTypes(['image/png', 'image/jpeg', 'image/svg+xml'])).toBe(
        'PNG, JPEG, SVG',
      )
    })
  })

  describe('convertFileList', () => {
    const pngFile = () => new File(['png'], 'image.png', { type: 'image/png' })

    // jsdom neither loads images nor draws on a canvas.
    beforeEach(() => {
      vi.stubGlobal(
        'Image',
        class {
          width = 10

          height = 10

          onload = () => {}

          set src(_value: string) {
            setTimeout(() => this.onload())
          }
        },
      )
      vi.spyOn(HTMLCanvasElement.prototype, 'getContext').mockReturnValue({
        drawImage: vi.fn(),
      } as unknown as CanvasRenderingContext2D)
      vi.spyOn(HTMLCanvasElement.prototype, 'toDataURL').mockImplementation(
        (type) => `data:${type};base64,Y29tcHJlc3NlZA==`,
      )
    })

    it('uses the type and file extension of an image compressed to another format', async () => {
      const [file] = await convertFileList([pngFile()], {
        compress: true,
        onCompress: () => ({ type: 'image/jpeg' }),
      })

      expect(file).toEqual({
        name: 'image.jpg',
        type: 'image/jpeg',
        content: 'data:image/jpeg;base64,Y29tcHJlc3NlZA==',
      })
    })

    it('keeps the type and name of an image compressed to the same format', async () => {
      const [file] = await convertFileList([pngFile()], { compress: true })

      expect(file).toMatchObject({ name: 'image.png', type: 'image/png' })
    })

    it('keeps the type and name of an image whose compression failed', async () => {
      vi.mocked(HTMLCanvasElement.prototype.toDataURL).mockImplementation(() => {
        throw new Error('tainted canvas')
      })

      const [file] = await convertFileList([pngFile()], {
        compress: true,
        onCompress: () => ({ type: 'image/jpeg' }),
      })

      expect(file).toMatchObject({ name: 'image.png', type: 'image/png' })
      expect(file.content).toMatch(/^data:image\/png;base64,/)
    })

    it('keeps the type and name of a file which is not compressed', async () => {
      const [file] = await convertFileList([pngFile()])

      expect(file).toMatchObject({ name: 'image.png', type: 'image/png' })
    })
  })
})
