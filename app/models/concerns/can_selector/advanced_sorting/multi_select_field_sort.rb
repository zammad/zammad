# Copyright (C) 2012-2027 Zammad Foundation, https://zammad-foundation.org/

module CanSelector
  class AdvancedSorting
    class MultiSelectFieldSort < SelectFieldSort
      include MultiValueFieldSorting

      data_type 'multiselect'
    end
  end
end
