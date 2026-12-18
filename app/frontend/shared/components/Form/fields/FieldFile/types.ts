// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import type { StoredFile } from '#shared/graphql/types.ts'
import type { AllowedFile } from '#shared/utils/files.ts'

import type { SetOptional } from 'type-fest'
import type { Component, InputHTMLAttributes } from 'vue'

export interface FieldFileProps {
  accept?: InputHTMLAttributes['accept']
  capture?: InputHTMLAttributes['capture']
  multiple?: InputHTMLAttributes['multiple']
  allowedFiles?: AllowedFile[]
  alternativeBackground?: boolean
}

export type FileUploaded = Pick<StoredFile, 'id' | 'name' | 'size' | 'type'> & {
  preview?: string
  isProcessing?: boolean
}

/** An uploaded file plus the locally held data URI, used for preview and download. */
export type FieldFileUploaded = FileUploaded & { content?: string }

/** A file that is still being sent to the upload cache, so it has no id yet. */
export type FieldFileLoading = SetOptional<FileUploaded, 'id'>

/**
 * The contract every app implements for `fieldFile.listComponent`. Desktop renders
 *   `CommonFileList`, mobile renders `CommonFilePreview` — the field itself only owns the
 *   upload cache, validation and the drop handling.
 */
export interface FieldFileListProps {
  files: FieldFileUploaded[]
  loadingFiles: FieldFileLoading[]
  canInteract: boolean
}

export interface FieldFileContext {
  uploadFiles(files: FileList | File[]): Promise<void>
}

export interface FileClassMap {
  button: string
  divider?: string
  listContainer: string
}

export interface FieldFileVisualConfig {
  buttonComponent: Component
  /** Renders the uploaded files, see `FieldFileListProps`. */
  listComponent: Component
  /**
   * Revealed while a file is dragged, behind the field content. Takes the `accept`, `active` and
   *   `label` props and emits `reveal` with whether it is on screen, and `file-drag` with whether a
   *   file is dragged at all. Without it, the field shows no drop zone.
   */
  dropZoneComponent?: Component
  /**
   * Whether the drag in progress started in the page. The drop zone stays hidden for such a drag,
   *   so the field refuses it. Without it, the field takes every drag.
   */
  isDragFromPage?: () => boolean
}
