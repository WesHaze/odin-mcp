package transport

import "core:mem/virtual"
import "core:os"
import "../server"

@(private)
write_all :: proc(file: ^os.File, data: string) -> bool {
	offset := 0
	for offset < len(data) {
		n, err := os.write_string(file, data[offset:])
		if err != nil || n <= 0 do return false
		offset += n
	}
	return true
}

// Blocking, sequential pump. Handlers borrow data until the end of one frame.
serve :: proc(s: ^server.Server, input := os.stdin, output := os.stdout, max_frame := 4*1024*1024) -> bool {
	arena: virtual.Arena
	if virtual.arena_init_growing(&arena) != nil do return false
	defer virtual.arena_destroy(&arena)
	frame: [dynamic]byte
	defer delete(frame)
	buf: [8192]byte
	for {
		n, err := os.read(input, buf[:])
		for ch in buf[:n] {
			if ch != '\n' {
				if len(frame) >= max_frame do return false
				append(&frame, ch)
				continue
			}

			{
				context.allocator = virtual.arena_allocator(&arena)
				context.temp_allocator = context.allocator
				reply := server.handle(s, string(frame[:]))
				if reply != "" && (!write_all(output, reply) || !write_all(output, "\n")) do return false
			}
			virtual.arena_free_all(&arena)
			clear(&frame)
		}
		if err != nil || n == 0 do return (err == nil || err == .EOF) && len(frame) == 0
	}
}
