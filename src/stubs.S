.intel_syntax noprefix
.text
unw_0:
stub_a:
    pushfq
unw_1:
    lock inc DWORD PTR [rip+a_hits]
    mov DWORD PTR [rip+a_hash], ebx
    popfq
unw_2:
    mov bpl, BYTE PTR [r15+0x10]
    and bpl, 1
    pushfq
unw_3:
    jz a_done
    lock inc DWORD PTR [rip+a_already]
    cmp DWORD PTR [rip+enabled], 0
    je a_done
cmp ebx, 0x56479F41
je a_match # VCIA
cmp ebx, 0x36F4173E
je a_match # Ambrosia
cmp ebx, 0xB12A0A24
je a_match # Balsero
cmp ebx, 0xECE4EE09
je a_match # Bayside
cmp ebx, 0xCDCA5611
je a_match # Belville
cmp ebx, 0x95228F71
je a_match # Bonanza
cmp ebx, 0xE4A8B377
je a_match # Buckskin Swamp
cmp ebx, 0x60E39D50
je a_match # Capri
cmp ebx, 0x3997008B
je a_match # Catalan Key
cmp ebx, 0x9F251DD8
je a_match # Crosstown
cmp ebx, 0x1F384860
je a_match # Dalton Island
cmp ebx, 0x7CF3687B
je a_match # Decor District
cmp ebx, 0x66A2E17C
je a_match # Downtown
cmp ebx, 0x4CEC5455
je a_match # Draper Island
cmp ebx, 0xE791B84C
je a_match # Emerald Springs
cmp ebx, 0xE313341F
je a_match # Gloriana Key
cmp ebx, 0xF8664824
je a_match # Grassrivers
cmp ebx, 0x315DEA54
je a_match # Grayson
cmp ebx, 0x3449F4D2
je a_match # Hamlet
cmp ebx, 0xCA5FA335
je a_match # Kelly County
cmp ebx, 0x1648C4D5
je a_match # Key Lento
cmp ebx, 0x5D863FBE
je a_match # La Perle
cmp ebx, 0x929D2EAD
je a_match # Leaf Links
cmp ebx, 0x7AFD4B35
je a_match # Leonard County
cmp ebx, 0x9FED6CDE
je a_match # Little Cuba
cmp ebx, 0x4FB5B74A
je a_match # Lummox County
cmp ebx, 0x34C7479F
je a_match # Mariana County
cmp ebx, 0xA060F298
je a_match # Mile Zero Air Station
cmp ebx, 0x3A23E5F9
je a_match # Millport
cmp ebx, 0xA190AD96
je a_match # Mount Kalaga National Park
cmp ebx, 0xAFFB0292
je a_match # Ocean Beach
cmp ebx, 0xC2FCF989
je a_match # Peacock Bay
cmp ebx, 0x9D36AE72
je a_match # Port Gellhorn
cmp ebx, 0x6A0FC78F
je a_match # Port Vice City
cmp ebx, 0xF6637AD6
je a_match # Rialto Islands
cmp ebx, 0x268E4438
je a_match # Rockridge
cmp ebx, 0x97B6D840
je a_match # Salton
cmp ebx, 0x317CA4DC
je a_match # Southside
cmp ebx, 0x77E6FFE0
je a_match # Southwind
cmp ebx, 0x11BC6333
je a_match # Starfish Island
cmp ebx, 0x817EF811
je a_match # Stockyard
cmp ebx, 0xDD9856DC
je a_match # Tequesta
cmp ebx, 0xA61A9B22
je a_match # Tequesta Retreat
cmp ebx, 0x3DFEE6FF
je a_match # Vice-Dale County
cmp ebx, 0x99240D99
je a_match # Waning Sands
cmp ebx, 0x8CDBAC58
je a_match # Washington Beach
cmp ebx, 0xDA21C37F
je a_match # Watson Bay
cmp ebx, 0x234881B8
je a_match # Waxman Island
    .byte 0x2e
jmp a_done
a_match:
    lock inc DWORD PTR [rip+a_override]
    mov DWORD PTR [rip+a_matched], ebx
    xor bpl,bpl
a_done:
    popfq
unw_4:
    .byte 0x2e
    jmp QWORD PTR [rip+a_resume]
.p2align 4
unw_5:
stub_b:
    pushfq
unw_6:
    lock inc DWORD PTR [rip+b_hits]
    mov DWORD PTR [rip+b_hash], ecx
    cmp DWORD PTR [rip+enabled],0
    je b_vanilla_path
    test r15,r15
    jz b_vanilla_path
    test BYTE PTR [r15+0x10],1
    jz b_vanilla_path
cmp ecx, 0x56479F41
je b_match # VCIA
cmp ecx, 0x36F4173E
je b_match # Ambrosia
cmp ecx, 0xB12A0A24
je b_match # Balsero
cmp ecx, 0xECE4EE09
je b_match # Bayside
cmp ecx, 0xCDCA5611
je b_match # Belville
cmp ecx, 0x95228F71
je b_match # Bonanza
cmp ecx, 0xE4A8B377
je b_match # Buckskin Swamp
cmp ecx, 0x60E39D50
je b_match # Capri
cmp ecx, 0x3997008B
je b_match # Catalan Key
cmp ecx, 0x9F251DD8
je b_match # Crosstown
cmp ecx, 0x1F384860
je b_match # Dalton Island
cmp ecx, 0x7CF3687B
je b_match # Decor District
cmp ecx, 0x66A2E17C
je b_match # Downtown
cmp ecx, 0x4CEC5455
je b_match # Draper Island
cmp ecx, 0xE791B84C
je b_match # Emerald Springs
cmp ecx, 0xE313341F
je b_match # Gloriana Key
cmp ecx, 0xF8664824
je b_match # Grassrivers
cmp ecx, 0x315DEA54
je b_match # Grayson
cmp ecx, 0x3449F4D2
je b_match # Hamlet
cmp ecx, 0xCA5FA335
je b_match # Kelly County
cmp ecx, 0x1648C4D5
je b_match # Key Lento
cmp ecx, 0x5D863FBE
je b_match # La Perle
cmp ecx, 0x929D2EAD
je b_match # Leaf Links
cmp ecx, 0x7AFD4B35
je b_match # Leonard County
cmp ecx, 0x9FED6CDE
je b_match # Little Cuba
cmp ecx, 0x4FB5B74A
je b_match # Lummox County
cmp ecx, 0x34C7479F
je b_match # Mariana County
cmp ecx, 0xA060F298
je b_match # Mile Zero Air Station
cmp ecx, 0x3A23E5F9
je b_match # Millport
cmp ecx, 0xA190AD96
je b_match # Mount Kalaga National Park
cmp ecx, 0xAFFB0292
je b_match # Ocean Beach
cmp ecx, 0xC2FCF989
je b_match # Peacock Bay
cmp ecx, 0x9D36AE72
je b_match # Port Gellhorn
cmp ecx, 0x6A0FC78F
je b_match # Port Vice City
cmp ecx, 0xF6637AD6
je b_match # Rialto Islands
cmp ecx, 0x268E4438
je b_match # Rockridge
cmp ecx, 0x97B6D840
je b_match # Salton
cmp ecx, 0x317CA4DC
je b_match # Southside
cmp ecx, 0x77E6FFE0
je b_match # Southwind
cmp ecx, 0x11BC6333
je b_match # Starfish Island
cmp ecx, 0x817EF811
je b_match # Stockyard
cmp ecx, 0xDD9856DC
je b_match # Tequesta
cmp ecx, 0xA61A9B22
je b_match # Tequesta Retreat
cmp ecx, 0x3DFEE6FF
je b_match # Vice-Dale County
cmp ecx, 0x99240D99
je b_match # Waning Sands
cmp ecx, 0x8CDBAC58
je b_match # Washington Beach
cmp ecx, 0xDA21C37F
je b_match # Watson Bay
cmp ecx, 0x234881B8
je b_match # Waxman Island
    .byte 0x2e
jmp b_vanilla_path
b_match:
    lock inc DWORD PTR [rip+b_skip]
    mov DWORD PTR [rip+b_skipped],ecx
    popfq
unw_7:
    mov eax,1
    ret
unw_8:
b_vanilla_path:
    lock inc DWORD PTR [rip+b_original]
    popfq
unw_9:
    jmp QWORD PTR [rip+setter]
.p2align 4
unw_10:
stub_c:
    jnz c_pass
    pushfq
unw_11:
    push rax
unw_12:
    lock inc DWORD PTR [rip+c_reject]
    mov eax,[rsi]
    mov DWORD PTR [rip+c_hash],eax
    pop rax
unw_13:
    popfq
unw_14:
    .byte 0x2e
    jmp QWORD PTR [rip+c_exit]
unw_15:
c_pass:
    .byte 0x2e
    jmp QWORD PTR [rip+c_resume]
.p2align 4
unw_16:
stub_d:
    pushfq
unw_17:
    lock inc DWORD PTR [rip+d_defer]
    mov eax,[rsi]
    mov DWORD PTR [rip+d_hash],eax
    popfq
unw_18:
    mov rax,QWORD PTR [rip+timer_ptr]
    mov eax,[rax]
    .byte 0x2e
    jmp QWORD PTR [rip+d_resume]
.p2align 4
unw_19:
stub_e:
    pushfq
unw_20:
    push rax
unw_21:
    lock inc DWORD PTR [rip+e_fallback]
    mov eax,[rsi]
    mov DWORD PTR [rip+e_hash],eax
    pop rax
unw_22:
    popfq
unw_23:
    mov DWORD PTR [rcx+0x13f8],0
    .byte 0x2e
    jmp QWORD PTR [rip+e_resume]
unw_end:
.org 0x1000,0xcc
a_resume: .quad 0
setter: .quad 0
c_exit: .quad 0
c_resume: .quad 0
timer_ptr: .quad 0
d_resume: .quad 0
e_resume: .quad 0
enabled: .long 0
a_hits: .long 0
a_already: .long 0
a_override: .long 0
a_hash: .long 0
a_matched: .long 0
b_hits: .long 0
b_skip: .long 0
b_original: .long 0
b_hash: .long 0
b_skipped: .long 0
c_reject: .long 0
c_hash: .long 0
d_defer: .long 0
d_hash: .long 0
e_fallback: .long 0
e_hash: .long 0
