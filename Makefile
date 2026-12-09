build/probe: probe/probe.swift
	mkdir -p build && swiftc -O probe/probe.swift -o build/probe

.PHONY: probe watch
probe: build/probe
	build/probe

watch: build/probe
	build/probe --watch
