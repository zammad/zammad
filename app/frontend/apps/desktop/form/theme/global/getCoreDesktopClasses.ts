// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { extendClasses } from '#shared/form/plugins/utils.ts'
import type { Classes } from '#shared/form/plugins/utils.ts'
import type { FormThemeClasses, FormThemeExtension } from '#shared/types/form.ts'

const innerInvalidAndErrorClasses = () => {
  const innerInvalidClasses =
    'formkit-invalid:outline formkit-invalid:outline-1 formkit-invalid:-outline-offset-1 formkit-invalid:outline-red-500 dark:hover:formkit-invalid:outline-red-500'

  const innerErrorsClasses = innerInvalidClasses.replace(/invalid/g, 'errors')

  return `${innerInvalidClasses} ${innerErrorsClasses}`
}

const textInputClasses = (classes: Classes = {}) =>
  extendClasses(classes, {
    wrapper: 'flex flex-col items-start justify-start',
    // `formkit-disabled:pointer-events-auto` undoes the global wrapper rule, so
    //   the content of a readonly field stays scrollable and selectable (#6494).
    input:
      'w-[inherit] grow bg-transparent px-2.5 py-2 placeholder:text-stone-200 read-only:text-stone-200 formkit-disabled:pointer-events-auto dark:placeholder:text-neutral-500 dark:read-only:text-neutral-500',
    label: 'mb-1 block text-sm text-normal',
    inner: `flex h-10 w-full items-center bg-blue-200 text-contrast formkit-alternative-background:bg-neutral-50 focus-within:outline focus-within:outline-1 focus-within:-outline-offset-1 focus-within:outline-blue-800 hover:outline hover:outline-1 hover:-outline-offset-1 hover:outline-blue-600 hover:focus-within:outline-blue-800 formkit-disabled:hover:outline-hidden formkit-disabled:focus-within:outline-hidden dark:bg-gray-700 dark:formkit-alternative-background:bg-gray-500 dark:hover:outline-blue-900 dark:hover:focus-within:outline-blue-800 ${innerInvalidAndErrorClasses()}`,
  })

// For select family of fields, we are styling the input element, since it has its own outline handling due to the
//   hover and focus interactions. We need to make sure that the invalid and error states always win when present.
const selectInputClasses = (classes: Classes = {}) =>
  extendClasses(classes, {
    input:
      'formkit-invalid:outline formkit-invalid:outline-1 formkit-invalid:-outline-offset-1 formkit-invalid:outline-red-500 formkit-errors:outline formkit-errors:outline-1 formkit-errors:-outline-offset-1 formkit-errors:outline-red-500',
  })

export const getCoreDesktopClasses: FormThemeExtension = (classes: FormThemeClasses) => {
  return {
    global: extendClasses(classes.global, {
      wrapper: 'formkit-disabled:opacity-50 formkit-disabled:pointer-events-none flex-grow',
      block: 'flex items-end',
      label:
        'formkit-required:required formkit-invalid:text-red-500 formkit-errors:text-red-500 mb-1 block text-sm text-normal',
      inner: 'rounded-lg text-sm',
      messages:
        'formkit-invalid:text-red-500 formkit-errors:text-red-500 mt-1 formkit-warning:text-yellow-700 dark:formkit-warning:text-yellow-300 formkit-warning:mt-2',
      help: 'mt-1 text-muted',
      prefixIcon:
        'relative flex h-4 w-4 items-center justify-center fill-current text-stone-200 hover:text-black focus-visible:rounded-xs focus-visible:outline-1 focus-visible:-outline-offset-1 focus-visible:outline-blue-800 ltr:ml-2.5 rtl:mr-2.5 dark:text-neutral-500 dark:hover:text-white',
      suffixIcon:
        'relative flex h-4 w-4 items-center justify-center fill-current text-stone-200 hover:text-black focus-visible:rounded-xs focus-visible:outline-1 focus-visible:outline-offset-1 focus-visible:outline-blue-800 ltr:mr-2.5 rtl:ml-2.5 dark:text-neutral-500 dark:hover:text-white',
    }),
    form: extendClasses(classes.form, {
      messages: 'mb-2.5 flex-wrap space-y-2',
    }),
    text: textInputClasses(classes.text),
    textarea: extendClasses(textInputClasses(classes.textarea), {
      inner: 'h-full',
    }),
    password: textInputClasses(classes.password),
    email: textInputClasses(classes.email),
    url: textInputClasses(classes.url),
    number: textInputClasses(classes.number),
    tel: textInputClasses(classes.tel),
    time: textInputClasses(classes.time),
    search: textInputClasses(classes.search),
    date: textInputClasses(classes.date),
    datetime: textInputClasses(classes.datetime),
    daterange: extendClasses(classes.daterange, {
      wrapper: 'flex flex-col items-start justify-start',
      label: 'mb-1 block text-sm text-normal',
      inner: 'w-full',
    }),
    checkbox: {
      outer: 'leading-none',
      wrapper:
        'inline-flex items-center cursor-pointer select-none [&:has(:focus-visible)]:outline [&:has(:focus-visible)]:outline-1 [&:has(:focus-visible)]:outline-offset-1 [&:has(:focus-visible)]:rounded-xs [&:has(:focus-visible)]:outline-blue-800',
      label: 'mb-0! text-sm text-normal formkit-required:after:invisible',
      inner:
        'relative isolate w-5 h-5 flex justify-center items-center ltr:mr-1 rtl:ml-1 formkit-label-hidden:m-0',
      // The input covers the styled box, so the checkbox itself takes the click.
      input:
        'peer absolute inset-0 z-10 h-full w-full cursor-pointer appearance-none focus:outline-hidden focus:ring-0 focus:ring-offset-0',
      decorator:
        'w-3 h-3 relative border rounded-xs bg-transparent peer-hover:border-black dark:peer-hover:border-white formkit-is-checked:peer-hover:border-black formkit-is-checked:peer-hover:text-contrast dark:formkit-is-checked:peer-hover:border-white',
      decoratorIcon:
        'absolute invisible formkit-is-checked:visible -top-px ltr:-left-px rtl:-right-px',
    },
    radio: extendClasses(classes.radio, {
      inner: 'ltr:mr-1 rtl:ml-1',
    }),
    imageUpload: extendClasses(classes.imageUpload, {
      inner:
        'formkit-invalid:outline formkit-invalid:outline-1 formkit-invalid:-outline-offset-1 formkit-invalid:outline-red-500 formkit-errors:outline formkit-errors:outline-1 formkit-errors:-outline-offset-1 formkit-errors:outline-red-500 w-full bg-blue-200 dark:bg-gray-700',
    }),
    select: selectInputClasses(classes.select),
    treeselect: selectInputClasses(classes.treeselect),
    autocomplete: selectInputClasses(classes.autocomplete),
    agent: selectInputClasses(classes.agent),
    customer: selectInputClasses(classes.customer),
    externalDataSource: selectInputClasses(classes.externalDataSource),
    rating: extendClasses(classes.rating, {
      label: 'mb-3',
      inner: 'mb-1',
    }),
    recipient: selectInputClasses(classes.recipient),
    ticket: selectInputClasses(classes.ticket),
    toggle: extendClasses(classes.toggle, {
      wrapper: 'flex h-10 flex-row-reverse items-center gap-1.5',
      label: '!mb-0 grow formkit-required:after:invisible',
      inner: 'leading-[0]',
    }),
    groupPermissions: extendClasses(classes.groupPermissions, {
      inner:
        'formkit-invalid:outline formkit-invalid:outline-1 formkit-invalid:-outline-offset-1 formkit-invalid:outline-red-500 formkit-errors:outline formkit-errors:outline-1 formkit-errors:-outline-offset-1 formkit-errors:outline-red-500 w-full bg-blue-200 dark:bg-gray-700',
    }),
    editor: extendClasses(classes.editor, {
      wrapper: 'max-w-full',
      input:
        'min-h-[92px] px-2.5 py-2 text-sm text-(--editor-text-color) outline-hidden formkit-disabled:pointer-events-auto dark:text-(--editor-text-color-dark)',
      inner:
        'group rounded-t-none bg-blue-200 dark:bg-gray-700 formkit-alternative-background:bg-neutral-50 dark:formkit-alternative-background:bg-gray-500',
    }),
    file: extendClasses(classes.file, {
      input: 'p-1',
      inner:
        'formkit-invalid:outline formkit-invalid:outline-1 formkit-invalid:-outline-offset-1 formkit-invalid:outline-red-500 formkit-errors:outline formkit-errors:outline-1 formkit-errors:-outline-offset-1 formkit-errors:outline-red-500 w-full bg-blue-200 dark:bg-gray-700 formkit-alternative-background:bg-neutral-50 dark:formkit-alternative-background:bg-gray-500',
      messages: 'px-4',
    }),
  }
}
