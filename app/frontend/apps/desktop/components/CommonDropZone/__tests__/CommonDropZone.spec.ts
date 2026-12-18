// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { waitFor } from '@testing-library/vue'
import { nextTick, ref } from 'vue'

import { renderComponent } from '#tests/support/components/index.ts'

import CommonDropZone from '../CommonDropZone.vue'

const isFileDragged = ref(false)
const draggedFileTypes = ref<string[]>([])

vi.mock('#desktop/composables/dragAndDrop/useFileDragOverWindow.ts', () => ({
  useFileDragOverWindow: () => ({ isFileDragged, draggedFileTypes }),
}))

describe('CommonDropZone.vue', () => {
  beforeEach(() => {
    isFileDragged.value = false
    draggedFileTypes.value = []
  })

  it('stays hidden while no file is dragged', () => {
    const view = renderComponent(CommonDropZone)

    expect(view.queryByTestId('dropZone')).not.toBeInTheDocument()
  })

  it('reveals itself while a file is dragged over the window', async () => {
    const view = renderComponent(CommonDropZone)

    isFileDragged.value = true

    const zone = await view.findByTestId('dropZone')

    expect(zone).toHaveAttribute('aria-hidden', 'true')
    // eslint-disable-next-line no-restricted-syntax -- the revealed and active states differ only in colour
    expect(zone).toHaveClasses(['border-dashed', 'border-muted'])
    // eslint-disable-next-line no-restricted-syntax -- the revealed state has no fill, the field shows through
    expect(zone).not.toHaveClass('bg-blue-600')
  })

  it('stays hidden while the dragged files are none it takes', async () => {
    isFileDragged.value = true
    draggedFileTypes.value = ['text/plain']

    const onReveal = vi.fn()
    const view = renderComponent(CommonDropZone, {
      props: { accept: ['image/png'], onReveal },
    })

    expect(view.queryByTestId('dropZone')).not.toBeInTheDocument()
    expect(onReveal).not.toHaveBeenCalled()

    draggedFileTypes.value = ['text/plain', 'image/png']

    expect(await view.findByTestId('dropZone')).toBeInTheDocument()
    expect(onReveal).toHaveBeenCalledWith(true)
  })

  it('tells of a dragged file it stays hidden for', async () => {
    isFileDragged.value = true
    draggedFileTypes.value = ['text/plain']

    const onFileDrag = vi.fn()
    const view = renderComponent(CommonDropZone, {
      props: { accept: ['image/png'], onFileDrag },
    })

    expect(view.queryByTestId('dropZone')).not.toBeInTheDocument()
    expect(onFileDrag).toHaveBeenLastCalledWith(true)

    isFileDragged.value = false
    await nextTick()

    expect(onFileDrag).toHaveBeenLastCalledWith(false)
  })

  it('reveals itself for a drag that names no file type', () => {
    isFileDragged.value = true

    const view = renderComponent(CommonDropZone, { props: { accept: ['image/png'] } })

    expect(view.getByTestId('dropZone')).toBeInTheDocument()
  })

  it('shows the active state while the file is over the zone', async () => {
    isFileDragged.value = true

    const view = renderComponent(CommonDropZone, { props: { active: true } })

    // eslint-disable-next-line no-restricted-syntax -- the revealed and active states differ only in colour
    expect(view.getByTestId('dropZone')).toHaveClasses([
      'border-dashed',
      'border-blue-800',
      'bg-blue-600',
      'dark:bg-blue-900',
    ])
  })

  it('draws only the outline over content that stays readable', async () => {
    isFileDragged.value = true

    const view = renderComponent(CommonDropZone, { props: { variant: 'outline' } })

    const zone = view.getByTestId('dropZone')

    // eslint-disable-next-line no-restricted-syntax -- the outline variant differs only in its fill and layer
    expect(zone).toHaveClasses(['border-dashed', 'border-muted'])
    // eslint-disable-next-line no-restricted-syntax -- the outline variant differs only in its fill and layer
    expect(zone).not.toHaveClass('-z-10')
    // eslint-disable-next-line no-restricted-syntax -- the corners come from the box it outlines
    expect(zone).toHaveClass('rounded-[inherit]')

    await view.rerender({ variant: 'outline', active: true })

    // eslint-disable-next-line no-restricted-syntax -- the revealed and active states differ only in colour
    expect(zone).toHaveClass('border-blue-800')
    // eslint-disable-next-line no-restricted-syntax -- the outline variant has no fill, the text shows through
    expect(zone).not.toHaveClass('bg-blue-600')
  })

  it('shows a centred label, turning white while the file is over the zone', async () => {
    isFileDragged.value = true

    const view = renderComponent(CommonDropZone, { props: { label: 'Drop files here' } })

    expect(view.getByTestId('dropZone')).toHaveTextContent('Drop files here')
    // eslint-disable-next-line no-restricted-syntax -- the label only changes colour against the fill
    expect(view.getByText('Drop files here')).not.toHaveClass('text-contrast!')

    await view.rerender({ label: 'Drop files here', active: true })

    // eslint-disable-next-line no-restricted-syntax -- the label only changes colour against the fill
    expect(view.getByText('Drop files here')).toHaveClass('text-contrast!')
  })

  it('tells the parent whether it is on screen', async () => {
    const view = renderComponent(CommonDropZone, {
      props: { label: 'Drop files here' },
      global: { stubs: { transition: false } },
    })

    expect(view.emitted('reveal')).toBeUndefined()

    isFileDragged.value = true
    await view.findByTestId('dropZone')

    expect(view.emitted('reveal')).toEqual([[true]])

    isFileDragged.value = false
    await nextTick()

    // Only once the zone has faded out.
    expect(view.emitted('reveal')).toEqual([[true]])
    await waitFor(() => expect(view.emitted('reveal')).toEqual([[true], [false]]))
    expect(view.queryByTestId('dropZone')).not.toBeInTheDocument()
  })

  it('tells a parent that mounts it in the middle of a drag', () => {
    isFileDragged.value = true

    const view = renderComponent(CommonDropZone)

    expect(view.emitted('reveal')).toEqual([[true]])
  })

  it('tells a parent that takes it away in the middle of a drag', () => {
    isFileDragged.value = true

    // The emitted events are gone with the unmounted wrapper.
    const onReveal = vi.fn()
    const onFileDrag = vi.fn()
    const view = renderComponent(CommonDropZone, { props: { onReveal, onFileDrag } })

    view.unmount()

    expect(onReveal.mock.calls).toEqual([[true], [false]])
    expect(onFileDrag.mock.calls).toEqual([[true], [false]])
  })
})
