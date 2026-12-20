package main

import "core:fmt"
import "core:os"
import "core:strings"
import p "../../protocol"

main :: proc() {
	context.allocator = context.temp_allocator
	data, err := os.read_entire_file(os.args[1], context.allocator)
	if err != nil do os.exit(2)
	failed, count := 0, 0
	for line in strings.split_lines(string(data)) {
		if line == "" do continue
		i := strings.index(line, "\t")
		name, body := line[:i], line[i+1:]
		value, ok := p.parse(body)
		negative := strings.has_prefix(name, "!")
		if negative do name = name[1:]
		if !ok || p.valid(name, value) == negative {
			fmt.eprintln("Unexpected verdict for", name, body[:min(100, len(body))])
			failed += 1
		}
		count += 1
	}
	fmt.println(count, "schema cases tested,", failed, "failures")
	if failed > 0 || count == 0 do os.exit(1)
}
