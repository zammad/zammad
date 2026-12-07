# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module CanPriorization
  extend ActiveSupport::Concern

  included do
    before_create :fill_prio
    before_update :rearrangement

    self.audit_log_attributes_ignored += %i[prio] if respond_to?(:audit_log_attributes_ignored)
  end

  def rearrangement
    # rearrange only in case of changed prio
    return true if !changes['prio']

    # an empty prio is rejected by the database on save
    return true if prio.nil?

    # Entries in the way move one step towards the old prio, which just became free.
    step        = prio > prio_was ? -1 : 1
    others      = self.class.where.not(id: id)
    other_prios = others.pluck(:prio)

    prios_in_the_way = []
    next_prio        = prio
    while other_prios.include?(next_prio)
      prios_in_the_way << next_prio
      next_prio += step
    end

    others.where(prio: prios_in_the_way).pluck(:id, :prio).each do |entry_id, entry_prio|
      rearrange_entry(entry_id, entry_prio + step)
    end
  end

  def fill_prio
    return true if prio.present?

    self.prio = self.class.calculate_prio
    true
  end

  def rearrange_entry(id, prio)
    # don't start rearranging logic for entrys that have already been rearranged
    self.class.without_callback(:update, :before, :rearrangement) do
      # fetch and update entry only if prio needs to change
      entry = self.class.where(
        id: id
      ).where.not(
        prio: prio
      ).take

      next if entry.blank?

      entry.update!(prio: prio)
    end
  end

  # methods defined here are going to extend the class, not the instance of it
  class_methods do
    def calculate_prio
      existing_maximum = maximum(:prio)

      return 0 if !existing_maximum

      existing_maximum + 1
    end
  end
end
