import * as Types from '#shared/graphql/types.ts';

import gql from 'graphql-tag';
export const AdminSettingAttributesFragmentDoc = gql`
    fragment adminSettingAttributes on Setting {
  id
  name
  area
  title
  description
  value
  attributes {
    name
    display
    dataType
    dataOption
    isInternal
    screens
  }
}
    `;