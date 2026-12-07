; ESPC.COM: the start screen's colours, for FDAUTO.BAT.  Built by
; dos/build-floppy.sh with nasm (nasm -f bin -o ESPC.COM espc.asm).
;
;   ESPC             the ESPC386 banner, four lines
;   ESPC <text>      the text as one line (after one blank: more of them
;                    indent it), with marks in it:
;                      {0E}  what follows is in this colour (two hex digits,
;                            a text mode attribute: 0E yellow, 07 grey ...)
;                      {cd}  the CD-ROM drive's letter and a colon ("D:"),
;                            or "--" without a CD-ROM driver (MSCDEX, SHSUCDX)
;
; Characters go to the screen through the BIOS (a colour needs that), the
; ends of lines through DOS, so that the screen scrolls as usual.  The text
; must fit the line: nothing wraps.

	org 100h

	mov ah, 0Fh             ; the video page, for the calls below
	int 10h
	mov [page], bh

	mov si, 81h             ; the command line: 80h its length, CR after it
	cmp byte [si], 0Dh
	je banner
	inc si                  ; (the blank after the name; more of them are the text's)
	call marked
	call newline
	mov ax, 4C00h
	int 21h

; ---- the banner: seven letters of a 5x7 font, two rows of dots to a line ----
banner:
	mov word [row], 0
.line:
	mov byte [attr], 07h
	mov al, ' '
	call putc
	mov word [glyph], 0
.glyph:
	mov byte [attr], 0Fh    ; ESPC: white
	cmp word [glyph], 4
	jb .colour
	mov byte [attr], 0Ch    ; 386: light red
.colour:
	mov ax, 7
	mul word [glyph]
	mov bx, [row]
	shl bx, 1
	add bx, ax
	mov al, [font + bx]
	mov [top], al
	mov byte [bottom], 0    ; (the seventh row of dots has nothing under it)
	cmp word [row], 3
	je .cols
	mov al, [font + bx + 1]
	mov [bottom], al
.cols:
	mov cx, 5
.col:
	mov al, ' '
	test byte [top], 10h
	jz .notop
	mov al, 0DFh            ; upper half
.notop:
	test byte [bottom], 10h
	jz .draw
	mov ah, 0DCh            ; lower half
	cmp al, ' '
	je .lower
	mov ah, 0DBh            ; both
.lower:
	mov al, ah
.draw:
	call putc
	shl byte [top], 1
	shl byte [bottom], 1
	loop .col
	mov al, ' '
	call putc
	inc word [glyph]
	cmp word [glyph], 7
	jb .glyph
	; what stands right of the letters on this line
	mov bx, [row]
	shl bx, 1
	mov si, [beside + bx]
	call marked
	call newline
	inc word [row]
	cmp word [row], 4
	jb .line
	mov ax, 4C00h
	int 21h

; ---- text at SI up to a 0 or a CR, with its {..} marks ----
marked:
	lodsb
	or al, al
	jz .done
	cmp al, 0Dh
	je .done
	cmp al, '{'
	jne .plain
	cmp byte [si + 2], '}'
	jne .plain
	mov ax, [si]            ; the two characters in the braces
	or ax, 2020h            ; (lower case)
	cmp ax, 'cd'
	je .cd
	call hex                ; AL, the first digit
	jc .brace
	mov bl, al
	mov al, ah
	call hex
	jc .brace
	shl bl, 4
	or bl, al
	mov [attr], bl
	add si, 3
	jmp marked
.brace:
	mov al, '{'
.plain:
	call putc
	jmp marked
.cd:
	add si, 3
	push si
	mov ax, 1500h           ; MSCDEX: BX drives, CX the first (0 = A:)
	xor bx, bx
	int 2Fh
	pop si
	or bx, bx
	jz .nocd
	mov al, cl
	add al, 'A'
	call putc
	mov al, ':'
	call putc
	jmp marked
.nocd:
	mov al, '-'
	call putc
	mov al, '-'
	call putc
	jmp marked
.done:
	ret

; AL a hex digit (either case): its value in AL, or carry set
hex:
	cmp al, '0'
	jb .no
	cmp al, '9'
	jbe .digit
	or al, 20h
	cmp al, 'a'
	jb .no
	cmp al, 'f'
	ja .no
	sub al, 'a' - 10
	clc
	ret
.digit:
	sub al, '0'
	clc
	ret
.no:
	stc
	ret

; AL in the colour [attr] at the cursor, which moves on
putc:
	push ax
	push bx
	push cx
	push dx
	push si
	mov ah, 09h
	mov bh, [page]
	mov bl, [attr]
	mov cx, 1
	int 10h
	mov ah, 03h
	mov bh, [page]
	int 10h
	inc dl
	mov ah, 02h
	int 10h
	pop si
	pop dx
	pop cx
	pop bx
	pop ax
	ret

newline:
	mov ah, 02h
	mov dl, 0Dh
	int 21h
	mov ah, 02h
	mov dl, 0Ah
	int 21h
	ret

; rows of five dots, top to bottom, the left dot is bit 4
font:
	db 11111b, 10000b, 10000b, 11110b, 10000b, 10000b, 11111b   ; E
	db 01111b, 10000b, 10000b, 01110b, 00001b, 00001b, 11110b   ; S
	db 11110b, 10001b, 10001b, 11110b, 10000b, 10000b, 10000b   ; P
	db 01110b, 10001b, 10000b, 10000b, 10000b, 10001b, 01110b   ; C
	db 11110b, 00001b, 00001b, 01110b, 00001b, 00001b, 11110b   ; 3
	db 01110b, 10001b, 10001b, 01110b, 10001b, 10001b, 01110b   ; 8
	db 01110b, 10000b, 10000b, 11110b, 10001b, 10001b, 01110b   ; 6

beside:
	dw .none, .what, .dos, .none
.none:	db 0
.what:	db '  {0F}A 386 PC on the Olimex ESP32-P4-PC', 0
.dos:	db '  {07}FreeDOS 1.4', 0

page:	db 0
attr:	db 07h
top:	db 0
bottom:	db 0
row:	dw 0
glyph:	dw 0
