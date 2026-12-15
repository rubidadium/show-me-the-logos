; Synthetic execution only: no game process or game installation is accessed.
option casemap:none
.code
run_stub PROC FRAME
    push rbx
    .pushreg rbx
    push rbp
    .pushreg rbp
    push rsi
    .pushreg rsi
    push rdi
    .pushreg rdi
    push r12
    .pushreg r12
    push r15
    .pushreg r15
    sub rsp,58h
    .allocstack 58h
    .endprolog
    mov r12,rcx
    mov [rsp+38h],rsp
    mov rax,06badf00dh
    mov [rsp+20h],rax
    mov r15,[r12+8]
    mov rsi,r15
    mov ebx,[r12+16]
    mov ecx,ebx
    mov edx,011112222h
    mov r8d,033334444h
    mov r9d,055556666h
    cmp qword ptr [r12+112],0
    je rcx_ready
    mov rcx,[r12+112]
rcx_ready:
    mov rbp,01122334455667788h
    push qword ptr [r12+24]
    popfq
    call qword ptr [r12]
    mov [r12+32],rax
    mov [r12+40],rbp
    pushfq
    pop qword ptr [r12+48]
    mov rax,rsp
    sub rax,[rsp+38h]
    mov [r12+56],rax
    mov [r12+64],rcx
    mov [r12+72],rdx
    mov [r12+80],r8
    mov [r12+88],r9
    mov [r12+96],rbx
    mov [r12+104],r15
    add rsp,58h
    pop r15
    pop r12
    pop rdi
    pop rsi
    pop rbp
    pop rbx
    ret
run_stub ENDP
stub_return PROC
    ret
stub_return ENDP
setter_return PROC
    mov rax,[rsp+28h]
    ret
setter_return ENDP
branch_taken PROC
    mov eax,1
    ret
branch_taken ENDP
branch_pass PROC
    mov eax,2
    ret
branch_pass ENDP
END
