# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

# For the relation of a selector whose joins find a single row per ticket (Selector::Sql#repeats_rows?):
#   no ticket comes back twice, so the tickets are counted without the grouping.
module Ticket::CanSelector::SingleRowPerTicket
  def count_rows
    unscope(:group, :order, :select).count(:all)
  end
end
