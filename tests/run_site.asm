.code
; rcx = patched address, edx = location, r8d = discovery state (-1 if absent),
; r9d = speed. Return the selected destination and the final hash in rax.
run_site PROC FRAME
    push rbx
    .pushreg rbx
    push rbp
    .pushreg rbp
    push rsi
    .pushreg rsi
    push r15
    .pushreg r15
    sub rsp, 40
    .allocstack 40
    .endprolog
    mov ebx, edx
    mov ebp, r8d
    lea rsi, [rsp+32]
    mov dword ptr [rsi], 12345678h
    mov r15, rsi
    test ebp, ebp
    jns present
    xor r15d, r15d
present:
    cmp r9d, 40
    call rcx
    shl rbx, 32
    or rax, rbx
    add rsp, 40
    pop r15
    pop rsi
    pop rbp
    pop rbx
    ret
run_site ENDP
END
