; SPDX-License-Identifier: GPL-3.0-or-later
; Copyright (c) 2026 rtzor (Palimbit). See LICENSE.
; Authored native-platform ROM: real SPI loader, SDRAM, IGA ROM window,
; 640KiB boundary and one FDC non-DMA sector, then EGA 80x25/8x14.
cpu 8086
bits 16
org 0
 cli
 cld
 xor ax,ax
 mov ds,ax
 mov ss,ax
 mov sp,0x7ffe
 ; Enable the native keyboard clock so its power-on AA can leave the MCU.
 mov al,0x40
 out 0x61,al
 ; SW9 is off: only the first 16KiB of the 32KiB IGA image is decoded.
 ; Check that visible bank and the open bus above it, then high system RAM.
 mov word [ss:0x502],1
 mov ax,0xc000
 mov es,ax
 cmp byte [es:0],0xa5
 jne failure
 cmp byte [es:0x3fff],0x5a
 jne failure
 cmp byte [es:0x7fff],0xff
 jne failure
 mov word [ss:0x502],2
 mov ax,0x9000
 mov es,ax
 mov word [es:0xfffe],0x1640
 cmp word [es:0xfffe],0x1640
 jne failure

 ; EMS: distinct first/last words of all128 pages via the actual CPU bus.
 mov word [ss:0x502],20
 mov ax,0xd000
 mov es,ax
 xor bx,bx
.fill_pages:
 mov dx,0x260
 mov al,bl
 out dx,al
 mov ax,bx
 xor ax,0xa500
 mov [es:0],ax
 xor ax,0xffff
 mov [es:0x3ffe],ax
 inc bx
 cmp bx,128
 jne .fill_pages
 xor bx,bx
.read_pages:
 mov dx,0x260
 mov al,bl
 out dx,al
 mov ax,bx
 xor ax,0xa500
 cmp [es:0],ax
 jne failure
 xor ax,0xffff
 cmp [es:0x3ffe],ax
 jne failure
 inc bx
 cmp bx,128
 jne .read_pages
 ; Two physical transactions of an odd8086 word cross the16K window.
 mov word [ss:0x502],21
 mov dx,0x260
 xor al,al
 out dx,al
 inc dx
 mov al,127
 out dx,al
 mov word [es:0x3fff],0x1640
 cmp word [es:0x3fff],0x1640
 jne failure
 mov al,128
 out dx,al
 cmp word [es:0x4000],0xffff
 jne failure
 mov word [es:0x4000],0
 mov al,127
 out dx,al
 cmp byte [es:0x4000],0x16
 jne failure
 ; Port alias at660h must address260h; readback remains FFh.
 mov dx,0x660
 mov al,64
 out dx,al
 in al,dx
 cmp al,0xff
 jne failure
 ; The native high conventional RAM and option ROM checks follow unchanged.
 ; Optional compatible card ROM is readonly, independent of IGA font banking.
 mov word [ss:0x502],10
 mov ax,0xc800
 mov es,ax
 cmp word [es:0],0xaa55
 jne failure
 mov word [es:0],0
 cmp word [es:0],0xaa55
 jne failure
 ; PIO read of the last20MB sector: C614/H3/S16 (zero-based Xebec).
 mov dx,0x323
 xor al,al
 out dx,al
 push cs
 pop ds
 ; Drive characteristics first, as the option ROM does: 615 cylinders, 4 heads.
 mov si,hd_init
 call hd_command
 mov bp,8
hd_param_loop:
 mov cx,0xffff
 mov dx,0x321
hd_param_wait:
 in al,dx
 and al,0x0f
 cmp al,0x09
 je hd_param_ready
 loop hd_param_wait
 jmp failure
hd_param_ready:
 lodsb
 dec dx
 out dx,al
 dec bp
 jnz hd_param_loop
 call hd_complete
 mov si,hd_last
 call hd_command
 mov cx,512
 mov bl,(2*71+41819*19+(41819>>8)*13)&255
hd_last_loop:
 call hd_receive
 cmp al,bl
 jne failure
 add bl,37
 loop hd_last_loop
 call hd_complete
 mov word [ss:0x502],11
 ; DMA3: host-independent source pattern at3000h, no HD image in FPGA RAM.
 mov ax,0xd000
 mov es,ax
 mov di,0x3000
 mov ax,0xa55a
 mov cx,256
 rep stosw
 mov al,0
 out 0x0d,al
 out 0x0c,al
 out 0x06,al
 mov al,0x30
 out 0x06,al
 mov al,0xff
 out 0x07,al
 mov al,1
 out 0x07,al
 mov al,0x0d
 out 0x82,al
 mov al,0x4b
 out 0x0b,al
 mov al,3
 out 0x0a,al
 mov dx,0x323
 out dx,al
 mov si,hd_write
 call hd_command
 call hd_complete
 mov word [ss:0x502],12
 ; Read back via DMA3 into a different buffer and compare all512 bytes.
 xor al,al
 out 0x0c,al
 out 0x06,al
 mov al,0x32
 out 0x06,al
 mov al,0xff
 out 0x07,al
 mov al,1
 out 0x07,al
 mov al,0x47
 out 0x0b,al
 mov al,3
 out 0x0a,al
 mov si,hd_read
 call hd_command
 call hd_complete
 mov ax,0xd000
 mov ds,ax
 mov si,0x3200
 mov cx,256
hd_compare:
 lodsw
 cmp ax,0xa55a
 jne failure
 loop hd_compare
 xor ax,ax
 mov ds,ax
 mov word [ss:0x502],13
 ; Conventional AdLib timer detection, through388h/389h on the native bus.
 mov ax,0x6004
 call opl_write
 mov ax,0x8004
 call opl_write
 mov dx,0x388
 in al,dx
 and al,0xe0
 jnz failure
 mov ax,0xff02
 call opl_write
 mov ax,0x2104
 call opl_write
 mov cx,2000
opl_timer_wait:
 loop opl_timer_wait
 mov dx,0x388
 in al,dx
 and al,0xc0
 cmp al,0xc0
 jne failure
 mov ax,0x8004
 call opl_write
 mov dx,0x378
 mov al,0xb6
 out dx,al
 in al,dx
 cmp al,0xb6
 jne failure

 ; Release 765A reset and allow its reset interrupt queue to settle.
 mov word [ss:0x502],3
 mov dx,0x3f2
 mov al,0x1c
 out dx,al
 mov cx,4000
reset_delay:
 loop reset_delay
 mov bp,4
sense_reset:
 mov al,8
 call send
 call receive
 call receive
 dec bp
 jnz sense_reset
 mov al,3
 call send
 mov al,0xdf
 call send
 mov al,1
 call send
 push cs
 pop ds
 mov si,read_command
 mov cx,9
command_loop:
 lodsb
 call send
 loop command_loop
 mov word [ss:0x502],4
 xor ax,ax
 mov ds,ax
 mov di,0x2000
 mov cx,512
 mov bl,0x5a
sector_loop:
 call receive
 mov [di],al
 cmp al,bl
 jne failure
 add bl,37
 inc di
 loop sector_loop
 mov word [ss:0x502],5
 call receive
 call receive
 mov [0x504],al
 cmp al,0x80
 jne failure
 mov cx,5
result_loop:
 call receive
 loop result_loop

%ifdef SINGLE_SIDE_SPT
 ; Check wiring through manager/service/motherboard with actual guest FDC I/O.
 mov word [ss:0x502],31
 mov al,3
 call send
 mov al,0xf0
 call send
 mov al,1
 call send
%macro single_read 1
 mov al,15
 call send
 xor al,al
 call send
 mov al,%1
 call send
 mov cx,0xffff
 mov bp,4
; The busy bit of a drive stays set until SENSE INTERRUPT STATUS reports the
; end of its seek; before that the command answers with the single byte 80h.
%%seek_wait:
 mov al,8
 call send
 call receive
 cmp al,0x80
 jne %%seek_ready
 loop %%seek_wait
 dec bp
 jnz %%seek_wait
 jmp failure
%%seek_ready:
 cmp al,0x20
 jne failure
 call receive
 cmp al,%1
 jne failure
 mov al,0x46
 call send
 xor al,al
 call send
 mov al,%1
 call send
 xor al,al
 call send
 mov al,SINGLE_SIDE_SPT
 call send
 mov al,2
 call send
 mov al,SINGLE_SIDE_SPT
 call send
 mov al,0x2a
 call send
 mov al,0xff
 call send
 mov cx,512
 mov bl,(0x5a+((%1+1)*SINGLE_SIDE_SPT-1)*19+((((%1+1)*SINGLE_SIDE_SPT-1)>>8)*13))&255
%%data:
 call receive
 cmp al,bl
 jne failure
 add bl,37
 loop %%data
 call receive
 cmp al,0x40
 jne failure
 call receive
 cmp al,0x80
 jne failure
 call receive
 or al,al
 jnz failure
 mov cx,4
%%result:
 call receive
 loop %%result
%endmacro
 single_read 1
 single_read 39
%endif
 mov word [ss:0x502],14
 ; Select B, independent seek to79, then last sector1439, above A's range.
 mov dx,0x3f2
 mov al,0x2d
 out dx,al
 mov al,3
 call send
 mov al,0xf0
 call send
 mov al,1
 call send
 mov al,15
 call send
 mov al,1
 call send
 mov al,79
 call send
 mov bp,4
 mov cx,0xffff
b_seek_wait:
 mov al,8
 call send
 call receive
 cmp al,0x80
 jne b_seek_ready
 loop b_seek_wait
 dec bp
 jnz b_seek_wait
 jmp failure
b_seek_ready:
 cmp al,0x21
 jne failure
 call receive
 cmp al,79
 jne failure
 push cs
 pop ds
 mov si,b_command
 mov cx,9
b_cmd_loop:
 lodsb
 call send
 loop b_cmd_loop
 mov cx,512
 mov bl,(71+1439*19+(1439>>8)*13)&255
b_read_loop:
 call receive
 cmp al,bl
 jne failure
 add bl,37
 loop b_read_loop
 mov cx,7
b_result_loop:
 call receive
 loop b_result_loop
 mov word [ss:0x502],6
 mov dx,0x3c2
 mov al,7
 out dx,al
 mov dx,0x3c4
%ifdef MONOCHROME
 mov ax,0x0001 ; nine dots per character
%else
 mov ax,0x0101
%endif
 out dx,ax
 mov ax,0x0402
 out dx,ax
 mov ax,0x0003
 out dx,ax
 mov ax,0x0604
 out dx,ax
 mov dx,0x3ce
 xor ax,ax
 out dx,ax
 mov ax,0x0001
 out dx,ax
 mov ax,0x0003
 out dx,ax
 mov ax,0x0005
 out dx,ax
 mov ax,0x0406
 out dx,ax
 mov ax,0xff08
 out dx,ax
 mov ax,0xa000
 mov es,ax
%ifdef CONCURRENT
 xor di,di ; the same drawing for all the characters
 mov cx,8192
%else
 mov di,0x820
 mov cx,32
%endif
 mov al,0xaa
 rep stosb
 mov dx,0x3c4
 mov ax,0x0302
 out dx,ax
 mov ax,0x0204
 out dx,ax
 mov dx,0x3ce
 mov ax,0x0e06
 out dx,ax
 mov ax,0xb800
 mov es,ax
 xor di,di
 mov cx,2000
 mov ax,0x0741
%ifdef CONCURRENT
c_text: ; every character different from its neighbours: the most font reads
 stosw
 add al,37
 loop c_text
%else
 rep stosw
%endif
 push cs
 pop ds
 mov si,timing
 xor bx,bx
 mov dx,0x3d4
crtc_loop:
 lodsb
 mov ah,al
 mov al,bl
 out dx,ax
 inc bx
 cmp bl,25
 jb crtc_loop
 mov dx,0x3da
 in al,dx
 mov dx,0x3c0
 mov al,7
 out dx,al
%ifdef MONOCHROME
 mov al,8 ; video without intensity
%endif
 out dx,al
 mov al,0x10
 out dx,al
 xor al,al
 out dx,al
 mov al,0x12
 out dx,al
 mov al,15
 out dx,al
 mov al,0x13
 out dx,al
%ifdef MONOCHROME
 mov al,8 ; no shift in nine-dot text
%else
 xor al,al
%endif
 out dx,al
 mov al,0x20
 out dx,al
%ifdef CONCURRENT
 ; The refresh of the PC as the BIOS leaves it: DMA channel 0, a byte
 ; every 18 counts of timer 1 (15 us).
 push ax
 out 0x0c,al
 xor al,al
 out 0x00,al
 out 0x00,al
 mov al,0xff
 out 0x01,al
 out 0x01,al
 mov al,0x58
 out 0x0b,al
 mov al,0
 out 0x0a,al
 mov al,0x54
 out 0x43,al
 mov al,18
 out 0x41,al
 pop ax
 ; The heaviest memory traffic of the machine, with the 350-line picture on:
 ; the CPU copies expanded memory to video memory while the hard disk (DMA3)
 ; and then drive B (DMA2) read into expanded memory. The two disks do not
 ; read at once: they share one sector buffer, so their bytes would wait for
 ; the host and load the memory less.
 cld
 mov word [ss:0x502],41
 mov bp,8
c_round:
 mov al,7 ; mask channel 3
 out 0x0a,al
 xor al,al
 out 0x0c,al
 out 0x06,al
 mov al,0x32
 out 0x06,al
 mov al,0xff
 out 0x07,al
 mov al,1
 out 0x07,al
 mov al,0x47
 out 0x0b,al
 mov al,3
 out 0x0a,al
 push cs
 pop ds
 mov si,hd_read
 call hd_command
 call c_copy
 call hd_complete
 dec bp
 jnz c_round
 mov word [ss:0x502],40
 push cs
 pop ds
 mov al,3
 call send
 mov al,0xdf
 call send
 mov al,2 ; DMA
 call send
 mov al,6 ; mask channel 2
 out 0x0a,al
 xor al,al
 out 0x0c,al
 out 0x04,al
 mov al,0x38
 out 0x04,al
 mov al,0xff
 out 0x05,al
 mov al,1
 out 0x05,al
 mov al,0x0d
 out 0x81,al
 mov al,0x46
 out 0x0b,al
 mov al,2
 out 0x0a,al
 mov si,b_command
 mov cx,9
c_cmd:
 lodsb
 call send
 loop c_cmd
 xor bx,bx
c_floppy_wait:
 call c_copy
 inc bx
 jz failure
 mov dx,0x3f4
 in al,dx
 and al,0xd0
 cmp al,0xd0 ; result phase
 jne c_floppy_wait
 mov [ss:0x506],bx
 mov word [ss:0x502],42
 call receive
 and al,0xc0
 jnz failure
 call receive
 and al,0x7f ; 10h would be an overrun
 jnz failure
 mov cx,5
c_result:
 call receive
 loop c_result
 mov word [ss:0x502],43
 mov ax,0xd000
 mov ds,ax
 mov si,0x3800
 mov cx,512
 mov bl,(71+1439*19+(1439>>8)*13)&255
c_floppy:
 lodsb
 cmp al,bl
 jne failure
 add bl,37
 loop c_floppy
 mov word [ss:0x502],44
 mov si,0x3200
 mov cx,256
c_disk:
 lodsw
 cmp ax,0xa55a
 jne failure
 loop c_disk
 mov word [ss:0x502],45
 mov ax,0xb800
 mov es,ax
 xor si,si
 mov di,0x5000
 mov cx,1024
 repe cmpsw
 jne failure
%endif
%ifdef TWO_DISKS
 ; Drive B reads through DMA2 while the hard disk writes through DMA3. They
 ; share one sector buffer, so this is slow; each byte has to reach its own
 ; place and nothing may be written anywhere else.
 mov word [ss:0x502],50
 mov ax,0xd000
 mov es,ax
 mov di,0x3000
 mov ax,0xc33c
 mov cx,256
 rep stosw
 mov di,0x3800
 xor ax,ax
 mov cx,256
 rep stosw
 mov al,7
 out 0x0a,al
 dec al
 out 0x0a,al
 xor al,al
 out 0x0c,al
 out 0x04,al
 mov al,0x38
 out 0x04,al
 mov al,0xff
 out 0x05,al
 mov al,1
 out 0x05,al
 xor al,al
 out 0x06,al
 mov al,0x30
 out 0x06,al
 mov al,0xff
 out 0x07,al
 mov al,1
 out 0x07,al
 mov al,0x0d
 out 0x81,al
 out 0x82,al
 mov al,0x46
 out 0x0b,al
 mov al,0x4b
 out 0x0b,al
 mov al,2
 out 0x0a,al
 inc al
 out 0x0a,al
 push cs
 pop ds
 mov al,3
 call send
 mov al,0xdf
 call send
 mov al,2 ; DMA
 call send
 mov si,b_command
 mov cx,9
t_cmd:
 lodsb
 call send
 loop t_cmd
 mov si,hd_write2
 call hd_command
 mov word [ss:0x502],51
 mov bp,40
t_disk:
 mov cx,0xffff
 mov dx,0x321
t_wait:
 in al,dx
 and al,0x0f
 cmp al,0x0f
 je t_done
 loop t_wait
 dec bp
 jnz t_disk
 jmp failure
t_done:
 call hd_complete
 mov word [ss:0x502],52
 mov bp,40
t_floppy:
 mov cx,0xffff
 mov dx,0x3f4
t_fwait:
 in al,dx
 and al,0xd0
 cmp al,0xd0
 je t_fdone
 loop t_fwait
 dec bp
 jnz t_floppy
 jmp failure
t_fdone:
 call receive
 mov [ss:0x50a],al
 call receive
 mov [ss:0x50b],al
 mov cx,5
t_result:
 call receive
 loop t_result
 mov word [ss:0x502],53
 test byte [ss:0x50a],0xc0
 jnz failure
 mov word [ss:0x502],54
 mov ax,0xd000
 mov ds,ax
 mov si,0x3800
 mov cx,512
 mov bl,(71+1439*19+(1439>>8)*13)&255
t_check:
 lodsb
 cmp al,bl
 jne failure
 add bl,37
 loop t_check
%endif
 xor ax,ax
 mov ds,ax
 mov word [0x500],0xbead
halt:
 hlt
 jmp halt
failure:
 xor ax,ax
 mov ds,ax
 mov word [0x500],0xe164
 jmp halt
send:
 push ax
 push cx
 mov cx,0xffff
 mov dx,0x3f4
send_wait:
 in al,dx
 and al,0xc0
 cmp al,0x80
 je send_ready
 loop send_wait
 jmp failure
send_ready:
 pop cx
 pop ax
 inc dx
 out dx,al
 ret
receive:
 push cx
 mov cx,0xffff
 mov dx,0x3f4
receive_wait:
 in al,dx
 and al,0xc0
 cmp al,0xc0
 je receive_ready
 loop receive_wait
 jmp failure
receive_ready:
 inc dx
 in al,dx
 pop cx
 ret
read_command: db 0x46,0,0,0,1,2,1,0x2a,0xff
timing:
 db 0x5b,0x4f,0x50,0x1c,0x54,0x19,0x6c,0x1f,0,13,0x20,0,0,0,0xff,0xff
 db 0x63,0x37,0x5d,0x28,13,0x5e,8,0xa3,0xff

%ifdef CONCURRENT
c_copy: ; 2 KB of expanded memory to video memory
 mov ax,0xd000
 mov ds,ax
 mov ax,0xb800
 mov es,ax
 xor si,si
 mov di,0x5000
 mov cx,1024
 rep movsw
 ret
%endif
hd_command:
 mov dx,0x722
 xor al,al
 out dx,al
 mov cx,6
hd_cmd_loop:
 lodsb
 mov dx,0x720
 out dx,al
 loop hd_cmd_loop
 ret
hd_receive:
 push cx
 mov cx,0xffff
 mov dx,0x321
hd_recv_wait:
 in al,dx
 and al,0x0f
 cmp al,0x0b
 je hd_recv_ready
 loop hd_recv_wait
 jmp failure
hd_recv_ready:
 dec dx
 in al,dx
 pop cx
 ret
hd_complete:
 push cx
 mov cx,0xffff
 mov dx,0x321
hd_done_wait:
 in al,dx
 and al,0x0f
 cmp al,0x0f
 je hd_done_ready
 loop hd_done_wait
 mov ah,0xee
 mov [ss:0x508],ax ; the last status seen
 jmp failure
hd_done_ready:
 dec dx
 in al,dx
 mov ah,0xdd
 mov [ss:0x508],ax ; the completion byte
 or al,al
 jnz failure
 pop cx
 ret
opl_write:
 push cx
 mov dx,0x788
 out dx,al
 mov cx,10
opl_address_wait:
 loop opl_address_wait
 inc dx
 mov al,ah
 out dx,al
 mov cx,60
opl_data_wait:
 loop opl_data_wait
 pop cx
 ret
hd_init: db 0x0c,0,0,0,0,0
 db 0x02,0x67,4,0x02,0x67,0x02,0x67,11 ; cylinders, heads, two cylinder limits, ECC burst
; Control byte 5: 70 us step pulses.
hd_last: db 8,3,0x90,0x66,1,5
hd_write: db 10,0,1,0,1,5
hd_write2: db 10,0,2,0,1,5
hd_read: db 8,0,1,0,1,5
b_command: db 0x46,5,79,1,9,2,9,0x2a,0xff

times 0x3ff0-($-$$) db 0xff
 jmp 0xfc00:0
times 0x4000-($-$$) db 0xff
