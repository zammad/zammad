// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

import { createKeywordMatcher, deaccent, splitLabelByMatch } from '#shared/utils/labelMatching.ts'

describe('deaccent', () => {
  it('strips every combining mark, not only the first one', () => {
    expect(deaccent('E\u0301milie Mu\u0308ller')).toBe('Emilie Muller')
  })

  it('strips combining marks from precomposed characters', () => {
    expect(deaccent('Émilie Müller')).toBe('Emilie Muller')
  })

  it('leaves text without combining marks untouched', () => {
    expect(deaccent('Zammad')).toBe('Zammad')
  })
})

describe('splitLabelByMatch', () => {
  it('returns the whole text as the leading fragment without a keyword', () => {
    expect(splitLabelByMatch('Zammad Foundation')).toEqual({
      before: 'Zammad Foundation',
      matched: '',
      after: '',
    })
  })

  it('returns the whole text as the leading fragment for a whitespace-only keyword', () => {
    expect(splitLabelByMatch('Zammad Foundation', '   ')).toEqual({
      before: 'Zammad Foundation',
      matched: '',
      after: '',
    })
  })

  it('returns the whole text as the leading fragment when the keyword does not occur', () => {
    expect(splitLabelByMatch('Zammad Foundation', 'missing')).toEqual({
      before: 'Zammad Foundation',
      matched: '',
      after: '',
    })
  })

  it('splits around the first occurrence of the keyword', () => {
    expect(splitLabelByMatch('Zammad Foundation', 'Foundation')).toEqual({
      before: 'Zammad ',
      matched: 'Foundation',
      after: '',
    })
  })

  it('matches case-insensitively', () => {
    expect(splitLabelByMatch('Zammad Foundation', 'zammad')).toEqual({
      before: '',
      matched: 'Zammad',
      after: ' Foundation',
    })
  })

  it('matches an unaccented keyword against accented text and keeps the accents', () => {
    expect(splitLabelByMatch('Cafe\u0301 Zammad', 'cafe')).toEqual({
      before: '',
      matched: 'Cafe\u0301',
      after: ' Zammad',
    })
  })

  it('keeps the offset correct after a combining mark', () => {
    expect(splitLabelByMatch('Cafe\u0301 Zammad', 'zammad')).toEqual({
      before: 'Cafe\u0301 ',
      matched: 'Zammad',
      after: '',
    })
  })

  it('keeps the offset correct after several combining marks', () => {
    expect(splitLabelByMatch('E\u0301milie Mu\u0308ller Zammad', 'zammad')).toEqual({
      before: 'E\u0301milie Mu\u0308ller ',
      matched: 'Zammad',
      after: '',
    })
  })

  it('treats the keyword as literal text rather than a pattern', () => {
    expect(splitLabelByMatch('Costs (net)', '(net)')).toEqual({
      before: 'Costs ',
      matched: '(net)',
      after: '',
    })
  })
})

describe('createKeywordMatcher', () => {
  const option = { value: 7, label: 'Émilie Müller', email: 'emilie@zammad.org', phone: 4930 }

  it('matches the label, ignoring case and combining marks', () => {
    expect(createKeywordMatcher('MULLER')(option)).toBe(true)
    expect(createKeywordMatcher('meier')(option)).toBe(false)
  })

  it('matches every option for an empty keyword', () => {
    expect(createKeywordMatcher('  ')(option)).toBe(true)
  })

  it('matches the value when there is no label', () => {
    expect(createKeywordMatcher('7')({ value: 7 })).toBe(true)
  })

  it('matches only the attributes it is given', () => {
    expect(createKeywordMatcher('zammad.org')(option)).toBe(false)
    expect(createKeywordMatcher('zammad.org', ['email'])(option)).toBe(true)
    expect(createKeywordMatcher('493', ['phone'])(option)).toBe(true)
  })

  it('matches an attribute of a nested record by its path', () => {
    const entry = {
      value: 3,
      label: 'Erika Mustermann',
      user: { login: 'erika', email: 'em@example.com' },
    }

    expect(createKeywordMatcher('example.com', ['user.email'])(entry)).toBe(true)
    expect(createKeywordMatcher('example.com', ['user.login'])(entry)).toBe(false)
    expect(createKeywordMatcher('x', ['user.missing', 'missing.email'])(entry)).toBe(false)
  })

  it('skips attributes the option does not have', () => {
    expect(createKeywordMatcher('x', ['missing'])(option)).toBe(false)
  })

  it('treats the keyword as literal text rather than a pattern', () => {
    expect(createKeywordMatcher('(net)')({ value: 1, label: 'Costs (net)' })).toBe(true)
  })
})
