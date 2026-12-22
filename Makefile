# SPDX-License-Identifier: MIT

.PHONY: app dmg run test lint format measure clean

app: ## Build build/Tare.app
	scripts/bundle.sh

dmg: ## Build build/Tare.dmg, for a release
	scripts/dmg.sh

run: ## Build the app and start it
	scripts/run.sh

test: ## Run the tests
	swift test

lint: ## Check the formatting
	swift format lint --strict --recursive --parallel Package.swift Sources Tests

format: ## Fix the formatting
	swift format --in-place --recursive --parallel Package.swift Sources Tests

measure: ## Weigh the running app
	scripts/measure.sh

clean:
	rm -rf .build build
