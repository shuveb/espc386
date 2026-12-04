; LBATEST.COM: writes a sector of 'A' at LBA 12000000 (5.7 GB into the disk),
; then 'B' 4 GB below it (where 'A' lands when the file offset is cut to 32
; or to 31 bits) and 'C' 2 GB below it (at 3.99 GB, an offset a signed 32-bit
; number cannot hold), reads the three back and prints what is there:
; "ABC OK".  Errorlevel 1 when a sector is not what was written or INT 13h
; fails.
; First hard disk, INT 13h extensions.  Only for a disk whose sectors there
; are free (a new 8 GB image).
;
;   nasm lbatest.asm -o LBATEST.COM
; then put it into the image from the web page (or PUT /api/file/...), boot
; the image and run it.
        bits 16
        cpu 386
        org 100h
        mov [dap_seg], ds
        mov si, tests
wr:     lodsb
        or al, al
        jz rd0
        mov di, buf
        mov cx, 512
        rep stosb
        mov eax, [si]
        add si, 4
        mov [dap_lba], eax
        mov ah, 43h
        call io
        jmp wr
rd0:    mov dx, msg
        mov ah, 9
        int 21h
        mov si, tests
rd:     lodsb
        or al, al
        jz done
        mov bl, al
        mov eax, [si]
        add si, 4
        mov [dap_lba], eax
        mov byte [buf], '?'
        mov ah, 42h
        call io
        mov dl, [buf]
        mov ah, 2
        int 21h
        cmp [buf], bl
        je rd
        mov byte [bad], 1
        jmp rd
done:   mov dx, ok
        cmp byte [bad], 0
        je pr
        mov dx, failed
pr:     mov ah, 9
        int 21h
        mov al, [bad]
        mov ah, 4Ch
        int 21h
io:     push si
        mov al, 0
        mov dl, 80h
        mov si, dap
        int 13h
        pop si
        jc ioerr
        ret
ioerr:  mov dx, ioe
        mov ah, 9
        int 21h
        mov ax, 4C01h
        int 21h
tests:  db 'A'
        dd 12000000
        db 'B'
        dd 12000000 - 8388608
        db 'C'
        dd 12000000 - 4194304
        db 0
msg:    db 'LBATEST $'
ok:     db ' OK', 13, 10, '$'
failed: db ' FAILED', 13, 10, '$'
ioe:    db ' INT 13h ERROR', 13, 10, '$'
bad:    db 0
dap:    db 16, 0
        dw 1
        dw buf
dap_seg: dw 0
dap_lba: dd 0
        dd 0
buf:    times 512 db 0
