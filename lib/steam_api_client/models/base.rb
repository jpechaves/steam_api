# frozen_string_literal: true

# What every model file needs to build its models. Each one requires this file, and
# the models it uses, so any of them can be required alone and in any order.
require_relative "../model"
require_relative "../model/scalars"
require_relative "../model/field"
