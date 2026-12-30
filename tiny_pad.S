// tiny_pad.S - Windows x64 어셈블리 메모장 (CRT 없음, Win32 API만 사용)
// 빌드: sh build.sh  (메뉴·단축키·한글 문구는 tiny_pad.rc)
#define WM_CREATE        0x0001
#define WM_DESTROY       0x0002
#define WM_SIZE          0x0005
#define WM_SETFOCUS      0x0007
#define WM_CLOSE         0x0010
#define WM_QUERYENDSESSION 0x0011
#define WM_PAINT         0x000F
#define WM_SETTEXT       0x000C
#define WM_MOUSEWHEEL    0x020A
#define EM_GETSEL        0x00B0
#define EM_GETRECT       0x00B2
#define EM_GETLINECOUNT  0x00BA
#define EM_LINEINDEX     0x00BB
#define EM_GETHANDLE     0x00BD
#define EM_GETFIRSTVISIBLELINE 0x00CE
#define EM_SETMARGINS    0x00D3
#define STATUS_H         22          // 상태 표시줄 높이
#define FONT_PX          16          // 기본 글자 크기
#define WM_COMMAND       0x0111
#define EM_SETSEL        0x00B1
#define EM_GETMODIFY     0x00B8
#define EM_SETMODIFY     0x00B9
#define CP_UTF8          65001
#define MAX_FILE         0x4000000   // 64MB. ponytail: 통째로 메모리에 올림, 더 크면 EDIT 대신 다른 뷰 필요
#define PATH_CHARS       32768
#define WM_SETFONT       0x0030
#define EM_SETLIMITTEXT  0x00C5
#define IDC_ARROW        32512
#define DEFAULT_GUI_FONT 17
#define WS_MAIN          0x12CF0000  // WS_OVERLAPPEDWINDOW | WS_VISIBLE | WS_CLIPCHILDREN
#define WS_EDIT          0x50201044  // CHILD|VISIBLE|VSCROLL|MULTILINE|AUTOVSCROLL|WANTRETURN

.intel_syntax noprefix

.section .rdata,"dr"
.balign 2
className: .string16 "TinyAsmPadClass"
winTitle:  .string16 "Tiny ASM Pad (x64)"
editClass: .string16 "EDIT"
defExt:    .string16 "txt"
filter:    .string16 "*.txt"
           .string16 "*.txt"
           .string16 "*.*"
           .string16 "*.*"
emptyStr:  .short 0
fmtNum:    .string16 "%u"
zeroChar:  .string16 "0"

.data
.balign 8
ofn:                                    // OPENFILENAMEW (152바이트)
    .quad 152, 0, 0, filter, 0          // lStructSize, hwndOwner(+8), hInstance, lpstrFilter, custom
    .long 0, 1                          // nMaxCustFilter, nFilterIndex
    .quad gTmp, PATH_CHARS, 0, 0, 0, 0  // lpstrFile(+48), nMaxFile, title, maxTitle, dir, caption
    .long 0, 0                          // Flags(+96), offsets
    .quad defExt, 0, 0, 0, 0, 0
chf:                                    // CHOOSEFONTW (104바이트)
    .quad 104, 0, 0, lf                 // lStructSize, hwndOwner(+8), hDC, lpLogFont
    .long 0, 0x1010041                  // SCREENFONTS|INITTOLOGFONT|FORCEFONTEXIST|NOVERTFONTS
    .quad 0, 0, 0, 0, 0, 0, 0, 0
lf:                                     // LOGFONTW (92바이트)
    .long -FONT_PX, 0, 0, 0, 400
    .byte 0, 0, 0, 1, 0, 0, 0, 0        // DEFAULT_CHARSET
    .string16 "Malgun Gothic"
    .skip 92 - (. - lf)
baseH:   .long FONT_PX                  // Ctrl+0으로 돌아갈 크기
gDigits: .long 3                        // 줄 번호 자릿수
gDirty:  .long 1
gShowNum: .long 8                       // 줄 번호 표시: MF_CHECKED(8) 또는 0

.bss
.balign 16
hInst: .skip 8
hEdit: .skip 8
wndcls: .skip 80                        // WNDCLASSEXW
message: .skip 48                       // MSG
hMain: .skip 8
hAccel: .skip 8
gSize: .skip 8
gBytes: .skip 8
gPath: .skip PATH_CHARS*2               // 현재 파일 (비어 있으면 새 문서)
gTmp: .skip PATH_CHARS*2                // 대화상자에서 고른 경로, 성공해야 gPath로 확정
strBuf: .skip 512
gBuf: .skip 512
gFmt: .skip 256
gOldProc: .skip 8
hFont: .skip 8
gState: .skip 16                        // 마지막으로 그린 상태: 첫 줄, 커서, 길이, 화면 줄 수
gTextSize: .skip 8
gTm: .skip 64                           // TEXTMETRICW (+0 = 줄 높이)
gLine: .skip 4
gCol: .skip 4
gTotal: .skip 4
gGutter: .skip 4
gWheel: .skip 4
undoCount: .skip 4
redoCount: .skip 4
undoBusy: .skip 4
undoTyping: .skip 4
undoItems: .skip 1024
redoItems: .skip 1024

.text
.globl start
start:
    push rbp
    mov  rbp, rsp
    and  rsp, -16
    sub  rsp, 96                        // 32(shadow) + 64(스택 인자 8개)

    xor  ecx, ecx
    call GetModuleHandleW
    mov  hInst[rip], rax

    xor  ecx, ecx
    mov  edx, IDC_ARROW
    call LoadCursorW

    lea  rcx, wndcls[rip]
    mov  dword ptr [rcx], 80            // cbSize
    mov  dword ptr [rcx + 4], 3         // CS_HREDRAW | CS_VREDRAW
    lea  rdx, WndProc[rip]
    mov  [rcx + 8], rdx                 // lpfnWndProc
    mov  rdx, hInst[rip]
    mov  [rcx + 24], rdx                // hInstance
    mov  [rcx + 40], rax                // hCursor
    mov  qword ptr [rcx + 48], 6        // COLOR_WINDOW + 1
    mov  qword ptr [rcx + 56], 1        // lpszMenuName = 리소스 1
    lea  rdx, className[rip]
    mov  [rcx + 64], rdx                // lpszClassName
    call RegisterClassExW

    mov  eax, 0x80000000                // CW_USEDEFAULT
    mov  [rsp + 32], rax                // X
    mov  [rsp + 40], rax                // Y
    mov  qword ptr [rsp + 48], 640      // Width
    mov  qword ptr [rsp + 56], 420      // Height
    mov  qword ptr [rsp + 64], 0        // hWndParent
    mov  qword ptr [rsp + 72], 0        // hMenu
    mov  rax, hInst[rip]
    mov  [rsp + 80], rax                // hInstance
    mov  qword ptr [rsp + 88], 0        // lpParam
    xor  ecx, ecx
    lea  rdx, className[rip]
    lea  r8, winTitle[rip]
    mov  r9d, WS_MAIN
    call CreateWindowExW
    test rax, rax
    jz   .Lexit

    mov  rcx, hInst[rip]
    mov  edx, 1
    call LoadAcceleratorsW
    mov  hAccel[rip], rax

.Lloop:
    lea  rcx, message[rip]
    xor  edx, edx
    xor  r8d, r8d
    xor  r9d, r9d
    call GetMessageW
    cmp  eax, 0
    jle  .Lexit
    mov  rcx, hMain[rip]
    mov  rdx, hAccel[rip]
    lea  r8, message[rip]
    call TranslateAcceleratorW
    test eax, eax
    jnz  .Lloop
    lea  rcx, message[rip]
    call TranslateMessage
    lea  rcx, message[rip]
    call DispatchMessageW
    jmp  .Lloop

.Lexit:
    xor  ecx, ecx
    call ExitProcess

// rcx=hwnd, edx=uMsg, r8=wParam, r9=lParam
WndProc:
    push rbp
    mov  rbp, rsp
    sub  rsp, 96
    cmp  edx, WM_CREATE
    je   .Lcreate
    cmp  edx, WM_SIZE
    je   .Lsize
    cmp  edx, WM_SETFOCUS
    je   .Lfocus
    cmp  edx, WM_DESTROY
    je   .Ldestroy
    cmp  edx, WM_PAINT
    je   .Lpaint
    cmp  edx, WM_COMMAND
    je   .Lcommand
    cmp  edx, WM_CLOSE
    je   .Lclose
    cmp  edx, WM_QUERYENDSESSION
    je   .Lendsession
    call DefWindowProcW
    leave
    ret

.Lpaint:
    call PaintMain
    jmp  .Lzero
.Lcommand:
    test r9, r9                         // 컨트롤 알림: EN_CHANGE만 본다
    jz   1f
    shr  r8d, 16
    cmp  r8d, 0x300
    jne  .Lzero
    mov  dword ptr gDirty[rip], 1
    jmp  .Lzero
1:  movzx eax, r8w
    cmp  eax, 101
    je   .Lnew
    cmp  eax, 102
    je   .Lopen
    cmp  eax, 103
    je   .Lsave
    cmp  eax, 104
    je   .Lsaveas
    cmp  eax, 105
    je   .Lclose
    cmp  eax, 106
    je   .Lselall
    cmp  eax, 107
    je   .Lfont
    cmp  eax, 108
    je   .Lzoomin
    cmp  eax, 109
    je   .Lzoomout
    cmp  eax, 110
    je   .Lzoomreset
    cmp  eax, 111
    je   .Ltogglenum
    cmp  eax, 0x300                     // 편집 메뉴 ID = WM_CUT/COPY/PASTE/UNDO 메시지 번호
    jb   .Lzero
    cmp  eax, 0x305
    ja   .Lzero
    cmp  eax, 0x304
    jne  1f
    call UndoStep
    jmp  .Lzero
1:  cmp  eax, 0x305
    jne  2f
    call RedoStep
    jmp  .Lzero
2:
    cmp  eax, 0x300
    je   .Ledit_command_snapshot
    cmp  eax, 0x302
    jne  3f
.Ledit_command_snapshot:
    mov  [rbp - 8], eax
    mov  dword ptr undoTyping[rip], 0
    call PushUndo
    mov  eax, [rbp - 8]
3:
    mov  edx, eax
    xor  r8d, r8d
    xor  r9d, r9d
    jmp  .Ltoedit
.Ltogglenum:
    xor  dword ptr gShowNum[rip], 8
    mov  rcx, hMain[rip]
    call GetMenu
    mov  rcx, rax
    mov  edx, 111
    mov  r8d, gShowNum[rip]
    call CheckMenuItem
    call Layout
    jmp  .Lzero
.Lzoomin:
    mov  ecx, 1
    call Zoom
    jmp  .Lzero
.Lzoomout:
    mov  ecx, -1
    call Zoom
    jmp  .Lzero
.Lfont:
    mov  rax, hMain[rip]
    mov  chf[rip + 8], rax
    lea  rcx, chf[rip]
    call ChooseFontW
    test eax, eax
    jz   .Lzero
    mov  eax, lf[rip]
    mov  ecx, eax
    neg  ecx
    cmovs ecx, eax
    mov  baseH[rip], ecx
.Lzoomreset:
    mov  eax, baseH[rip]
    neg  eax
    mov  lf[rip], eax
    call ApplyFont
    jmp  .Lzero
.Lselall:
    mov  edx, EM_SETSEL
    xor  r8d, r8d
    mov  r9, -1
.Ltoedit:
    mov  rcx, hEdit[rip]
    call SendMessageW
    jmp  .Lzero
.Lnew:
    call ConfirmDiscard
    test eax, eax
    jz   .Lzero
    mov  dword ptr undoCount[rip], 0
    mov  dword ptr redoCount[rip], 0
    mov  dword ptr undoTyping[rip], 0
    mov  rcx, hEdit[rip]
    lea  rdx, emptyStr[rip]
    call SetWindowTextW
    mov  word ptr gTmp[rip], 0
    call Adopt
    jmp  .Lzero
.Lopen:
    call ConfirmDiscard
    test eax, eax
    jz   .Lzero
    xor  ecx, ecx
    call AskPath
    test eax, eax
    jz   .Lzero
    call LoadFile
    jmp  .Lzero
.Lsave:
    xor  ecx, ecx
    call SaveFile
    jmp  .Lzero
.Lsaveas:
    mov  ecx, 1
    call SaveFile
    jmp  .Lzero

.Lclose:
    call ConfirmDiscard
    test eax, eax
    jz   .Lzero
    mov  rcx, hMain[rip]
    call DestroyWindow
    jmp  .Lzero

.Lendsession:                           // 로그오프·종료 때도 저장 여부 확인
    call ConfirmDiscard
    leave
    ret

.Lcreate:
    mov  hMain[rip], rcx
    mov  [rsp + 64], rcx                // hWndParent
    xor  eax, eax
    mov  [rsp + 32], rax                // 위치·크기 0 (WM_SIZE에서 조정)
    mov  [rsp + 40], rax
    mov  [rsp + 48], rax
    mov  [rsp + 56], rax
    mov  qword ptr [rsp + 72], 1        // Child ID
    mov  rax, hInst[rip]
    mov  [rsp + 80], rax
    mov  qword ptr [rsp + 88], 0
    xor  ecx, ecx
    lea  rdx, editClass[rip]
    xor  r8d, r8d
    mov  r9d, WS_EDIT
    call CreateWindowExW
    mov  hEdit[rip], rax

    mov  rcx, hEdit[rip]                // 글자 수 제한 해제
    mov  edx, EM_SETLIMITTEXT
    xor  r8d, r8d
    xor  r9d, r9d
    call SendMessageW

    mov  rcx, hInst[rip]
    mov  edx, 5
    lea  r8, gFmt[rip]
    mov  r9d, 128
    call LoadStringW
    mov  rcx, hEdit[rip]                // 스크롤·커서 이동을 알기 위해 서브클래싱
    mov  edx, -4                        // GWLP_WNDPROC
    lea  r8, EditProc[rip]
    call SetWindowLongPtrW
    mov  gOldProc[rip], rax
    call ApplyFont
    mov  rcx, hEdit[rip]
    mov  edx, EM_SETMARGINS
    mov  r8d, 3
    mov  r9d, 0x00040004
    call SendMessageW
    call Sync
    jmp  .Lzero

.Lsize:
    cmp  r8d, 1                         // 최소화 때는 그대로 둬서 스크롤 위치 유지
    je   .Lzero
    call Layout
    jmp  .Lzero

.Lfocus:
    mov  rcx, hEdit[rip]
    test rcx, rcx
    jz   .Lzero
    call SetFocus
    jmp  .Lzero

.Ldestroy:
    xor  ecx, ecx
    call PostQuitMessage

.Lzero:
    xor  eax, eax
    leave
    ret

// ecx=문자열 ID, edx=MessageBox 플래그 -> eax=누른 버튼
Say:
    push rbp
    mov  rbp, rsp
    sub  rsp, 32
    mov  [rbp + 24], edx
    mov  edx, ecx
    mov  rcx, hInst[rip]
    lea  r8, strBuf[rip]
    mov  r9d, 256
    call LoadStringW
    mov  rcx, hMain[rip]
    lea  rdx, strBuf[rip]
    lea  r8, winTitle[rip]
    mov  r9d, [rbp + 24]
    call MessageBoxW
    leave
    ret

// 저장 안 한 내용이 있으면 묻는다 -> eax=1 계속, 0 취소
ConfirmDiscard:
    push rbp
    mov  rbp, rsp
    sub  rsp, 32
    mov  rcx, hEdit[rip]
    mov  edx, EM_GETMODIFY
    xor  r8d, r8d
    xor  r9d, r9d
    call SendMessageW
    test eax, eax
    jz   1f
    mov  ecx, 1
    mov  edx, 0x33                      // MB_YESNOCANCEL | MB_ICONWARNING
    call Say
    cmp  eax, 7                         // IDNO
    je   1f
    cmp  eax, 6                         // IDYES
    jne  2f
    xor  ecx, ecx
    call SaveFile
    leave
    ret
1:  mov  eax, 1
    leave
    ret
2:  xor  eax, eax
    leave
    ret

// ecx=0 열기, 1 저장 -> eax!=0 이면 gTmp에 경로
AskPath:
    push rbp
    mov  rbp, rsp
    sub  rsp, 32
    mov  rax, hMain[rip]
    mov  ofn[rip + 8], rax
    test ecx, ecx
    jnz  1f
    mov  word ptr gTmp[rip], 0
    mov  dword ptr ofn[rip + 96], 0x8180C   // EXPLORER|FILEMUSTEXIST|PATHMUSTEXIST|NOCHANGEDIR|HIDEREADONLY
    lea  rcx, ofn[rip]
    call GetOpenFileNameW
    leave
    ret
1:  lea  rcx, gTmp[rip]
    lea  rdx, gPath[rip]
    call lstrcpyW
    mov  dword ptr ofn[rip + 96], 0x8080E   // EXPLORER|PATHMUSTEXIST|NOCHANGEDIR|HIDEREADONLY|OVERWRITEPROMPT
    lea  rcx, ofn[rip]
    call GetSaveFileNameW
    leave
    ret

// gTmp를 현재 파일로 확정: 제목 갱신, 수정 표시 해제
Adopt:
    push rbp
    mov  rbp, rsp
    sub  rsp, 32
    lea  rcx, gPath[rip]
    lea  rdx, gTmp[rip]
    call lstrcpyW
    lea  rdx, gPath[rip]
    lea  rax, winTitle[rip]
    cmp  word ptr [rdx], 0
    cmove rdx, rax
    mov  rcx, hMain[rip]
    call SetWindowTextW
    mov  rcx, hEdit[rip]
    mov  edx, EM_SETMODIFY
    xor  r8d, r8d
    xor  r9d, r9d
    call SendMessageW
    leave
    ret

// ecx=1 이면 항상 경로를 묻는다. UTF-8로 저장 -> eax=1 성공, 0 취소/실패
SaveFile:
    push rbp
    mov  rbp, rsp
    sub  rsp, 112
    mov  [rbp - 8], rbx
    mov  [rbp - 16], rsi
    mov  [rbp - 24], rdi
    xor  ebx, ebx
    test ecx, ecx
    jnz  1f
    cmp  word ptr gPath[rip], 0
    je   1f
    lea  rcx, gTmp[rip]
    lea  rdx, gPath[rip]
    call lstrcpyW
    jmp  2f
1:  mov  ecx, 1
    call AskPath
    test eax, eax
    jz   .Lsv_ret
2:  mov  rcx, hEdit[rip]
    call GetWindowTextLengthW
    mov  esi, eax                       // 글자 수
    lea  rdx, [rsi + rsi*4 + 16]        // UTF-16(2n+2) + UTF-8(최대 3n)
    xor  ecx, ecx
    call GlobalAlloc
    test rax, rax
    jz   .Lsv_fail
    mov  rbx, rax
    lea  rdi, [rbx + rsi*2 + 2]
    mov  rcx, hEdit[rip]
    mov  rdx, rbx
    lea  r8d, [rsi + 1]
    call GetWindowTextW
    cmp  eax, esi
    jne  .Lsv_fail
    xor  eax, eax
    test esi, esi
    jz   3f
    mov  ecx, CP_UTF8
    xor  edx, edx
    mov  r8, rbx
    mov  r9d, esi
    mov  [rsp + 32], rdi
    lea  eax, [rsi + rsi*2]
    mov  [rsp + 40], rax
    mov  qword ptr [rsp + 48], 0
    mov  qword ptr [rsp + 56], 0
    call WideCharToMultiByte
    test eax, eax
    jz   .Lsv_fail
3:  mov  esi, eax                       // 바이트 수. 변환이 끝난 뒤에야 파일을 비운다
    lea  rcx, gTmp[rip]
    mov  edx, 0x40000000                // GENERIC_WRITE
    xor  r8d, r8d
    xor  r9d, r9d
    mov  qword ptr [rsp + 32], 2        // CREATE_ALWAYS
    mov  qword ptr [rsp + 40], 0x80
    mov  qword ptr [rsp + 48], 0
    call CreateFileW
    cmp  rax, -1
    je   .Lsv_fail
    mov  [rbp - 32], rax
    mov  rcx, rax
    mov  rdx, rdi
    mov  r8d, esi
    lea  r9, gBytes[rip]
    mov  qword ptr [rsp + 32], 0
    call WriteFile
    mov  edi, eax
    mov  rcx, [rbp - 32]
    call CloseHandle
    test edi, edi
    jz   .Lsv_fail
    cmp  dword ptr gBytes[rip], esi
    jne  .Lsv_fail
    call Adopt
    mov  esi, 1
    jmp  .Lsv_free
.Lsv_fail:
    mov  ecx, 4
    mov  edx, 0x10
    call Say
    xor  esi, esi
.Lsv_free:
    mov  rcx, rbx
    call GlobalFree
    mov  eax, esi
.Lsv_ret:
    mov  rbx, [rbp - 8]
    mov  rsi, [rbp - 16]
    mov  rdi, [rbp - 24]
    leave
    ret

// gTmp 파일을 연다. UTF-8 / UTF-16LE(BOM) / 시스템 코드페이지(한국어 = CP949)
LoadFile:
    push rbp
    mov  rbp, rsp
    sub  rsp, 96
    mov  [rbp - 8], rbx
    mov  [rbp - 16], rsi
    mov  [rbp - 24], rdi
    xor  ebx, ebx
    lea  rcx, gTmp[rip]
    mov  edx, 0x80000000                // GENERIC_READ
    mov  r8d, 3                         // 읽기·쓰기 공유
    xor  r9d, r9d
    mov  qword ptr [rsp + 32], 3        // OPEN_EXISTING
    mov  qword ptr [rsp + 40], 0
    mov  qword ptr [rsp + 48], 0
    call CreateFileW
    cmp  rax, -1
    je   .Lld_fail
    mov  rdi, rax                       // 파일 핸들
    mov  rcx, rax
    lea  rdx, gSize[rip]
    call GetFileSizeEx
    test eax, eax
    jz   .Lld_close
    mov  rsi, gSize[rip]
    cmp  rsi, MAX_FILE
    ja   .Lld_close
    imul rdx, rsi, 7                    // 원본 n + UTF-16 2n + CRLF 변환 4n
    add  rdx, 64
    xor  ecx, ecx
    call GlobalAlloc
    test rax, rax
    jz   .Lld_close
    mov  rbx, rax
    mov  rcx, rdi
    mov  rdx, rbx
    mov  r8d, esi
    lea  r9, gBytes[rip]
    mov  qword ptr [rsp + 32], 0
    call ReadFile
    mov  [rbp - 32], eax
    mov  rcx, rdi
    call CloseHandle
    cmp  dword ptr [rbp - 32], 0
    je   .Lld_fail
    cmp  dword ptr gBytes[rip], esi
    jne  .Lld_fail

    lea  rdi, [rbx + rsi + 16]          // UTF-16 버퍼
    and  rdi, -2
    mov  [rbp - 40], rdi
    lea  rax, [rdi + rsi*2 + 8]
    mov  [rbp - 48], rax                // CRLF 변환 결과
    mov  rdi, rbx                       // 디코딩할 위치
    cmp  esi, 2
    jb   2f
    cmp  word ptr [rdi], 0xFEFF
    jne  1f
    test esi, 1
    jnz  .Lld_nottext
    add  rdi, 2
    mov  [rbp - 40], rdi
    lea  eax, [rsi - 2]
    shr  eax, 1
    jmp  4f
1:  cmp  esi, 3
    jb   2f
    cmp  word ptr [rdi], 0xBBEF
    jne  2f
    cmp  byte ptr [rdi + 2], 0xBF
    jne  2f
    add  rdi, 3
    sub  esi, 3
2:  xor  eax, eax
    test esi, esi
    jz   4f
    mov  ecx, CP_UTF8
    call .Ldecode
    test eax, eax
    jnz  4f
    xor  ecx, ecx                       // CP_ACP
    call .Ldecode
    test eax, eax
    jz   .Lld_nottext

4:  mov  ecx, eax                       // 줄바꿈을 CRLF로 통일, NUL이 있으면 거부
    mov  rsi, [rbp - 40]
    mov  rdi, [rbp - 48]
5:  test ecx, ecx
    jz   8f
    dec  ecx
    lodsw
    test ax, ax
    jz   .Lld_nottext
    cmp  ax, 10
    je   7f
    cmp  ax, 13
    je   6f
    stosw
    jmp  5b
6:  test ecx, ecx
    jz   7f
    cmp  word ptr [rsi], 10
    jne  7f
    add  rsi, 2
    dec  ecx
7:  mov  eax, 0x000A000D
    stosd
    jmp  5b
8:  mov  word ptr [rdi], 0
    mov  rcx, hEdit[rip]
    mov  rdx, [rbp - 48]
    call SetWindowTextW
    test eax, eax
    jz   .Lld_fail
    mov  dword ptr undoCount[rip], 0
    mov  dword ptr redoCount[rip], 0
    mov  dword ptr undoTyping[rip], 0
    call Adopt
    jmp  .Lld_free

.Lld_close:
    mov  rcx, rdi
    call CloseHandle
.Lld_fail:
    mov  ecx, 2
    jmp  9f
.Lld_nottext:
    mov  ecx, 3
9:  mov  edx, 0x10
    call Say
.Lld_free:
    mov  rcx, rbx
    call GlobalFree
    mov  rbx, [rbp - 8]
    mov  rsi, [rbp - 16]
    mov  rdi, [rbp - 24]
    leave
    ret

// ecx=코드페이지, rdi=원본, esi=바이트 수, [rbp-40]=출력 -> eax=글자 수, 잘못된 바이트가 있으면 0
.Ldecode:
    sub  rsp, 56
    mov  edx, 8                         // MB_ERR_INVALID_CHARS
    mov  r8, rdi
    mov  r9d, esi
    mov  rax, [rbp - 40]
    mov  [rsp + 32], rax
    mov  [rsp + 40], rsi
    call MultiByteToWideChar
    add  rsp, 56
    ret

// EDIT 원래 프로시저를 직접 호출. ecx=메시지, rdx=wParam, r8=lParam
EdMsg:
    sub  rsp, 56
    mov  [rsp + 32], r8
    mov  r9, rdx
    mov  r8d, ecx
    mov  rdx, hEdit[rip]
    mov  rcx, gOldProc[rip]
    call CallWindowProcW
    add  rsp, 56
    ret

EditProc:
    push rbp
    mov  rbp, rsp
    sub  rsp, 64
    mov  [rbp + 24], edx
    cmp  edx, WM_MOUSEWHEEL
    jne  1f
    test r8b, 8                         // MK_CONTROL
    jz   1f
    mov  eax, r8d
    sar  eax, 16
    add  eax, gWheel[rip]               // 터치패드의 작은 값은 120까지 모은다
    cdq
    mov  ecx, 120
    idiv ecx
    mov  gWheel[rip], edx
    mov  ecx, eax
    call Zoom
    xor  eax, eax
    leave
    ret
1:  cmp  edx, 0x0102                    // merge consecutive printable input
    jne  .Ledit_keydown
    cmp  r8d, 32
    jb   .Lchar_boundary
    cmp  r8d, 127
    jae  .Lchar_boundary
    cmp  dword ptr undoTyping[rip], 0
    jne  .Ledit_forward
    mov  dword ptr undoTyping[rip], 1
    jmp  .Lrecord_char
.Lchar_boundary:
    mov  dword ptr undoTyping[rip], 0
.Lrecord_char:
    jmp  .Lrecord_snapshot
.Ledit_keydown:
    cmp  edx, 0x0100
    jne  .Ledit_forward
    mov  dword ptr undoTyping[rip], 0
    cmp  r8d, 8                         // Backspace
    je   .Lrecord_snapshot
    cmp  r8d, 46                        // Delete
    jne  .Ledit_forward
.Lrecord_snapshot:
    mov  [rbp - 16], rcx
    mov  [rbp - 24], r8
    mov  [rbp - 32], r9
    call PushUndo
    mov  rcx, [rbp - 16]
    mov  r8, [rbp - 24]
    mov  r9, [rbp - 32]
    mov  edx, [rbp + 24]
.Ledit_forward:
    mov  [rsp + 32], r9
    mov  r9, r8
    mov  r8d, edx
    mov  rdx, rcx
    mov  rcx, gOldProc[rip]
    call CallWindowProcW
    mov  [rbp - 8], rax
    mov  ecx, [rbp + 24]
    cmp  ecx, WM_SETTEXT
    je   2f
    cmp  ecx, 0x100                     // 그리기 등 내부 메시지는 건너뛰고 EM_*와 입력·스크롤만
    jae  3f
    cmp  ecx, 0xB0
    jb   4f
    cmp  ecx, 0xDF
    ja   4f
    jmp  3f
2:  mov  dword ptr gDirty[rip], 1
3:  call Sync
4:  mov  rax, [rbp - 8]
    leave
    ret

// Snapshot the current text and selection on the undo stack.
PushUndo:
    push rbp
    mov  rbp, rsp
    sub  rsp, 80
    mov  [rbp - 8], rbx
    mov  [rbp - 16], rsi
    mov  [rbp - 24], rdi
    mov  eax, undoCount[rip]
    cmp  eax, 64
    jb   1f
    mov  eax, 63
1:  imul eax, eax, 16
    lea  rdi, undoItems[rip]
    add  rdi, rax
    mov  rcx, hEdit[rip]
    call GetWindowTextLengthW
    mov  esi, eax
    lea  rdx, [rsi*2 + 2]
    xor  ecx, ecx
    call GlobalAlloc
    test rax, rax
    jz   .Lpush_done
    mov  [rdi], rax
    mov  rcx, hEdit[rip]
    mov  rdx, rax
    lea  r8d, [rsi + 1]
    call GetWindowTextW
    mov  rcx, hEdit[rip]
    mov  edx, EM_GETSEL
    lea  r8, [rbp - 32]
    lea  r9, [rbp - 36]
    call SendMessageW
    mov  eax, [rbp - 32]
    mov  [rdi + 8], eax
    mov  eax, [rbp - 36]
    mov  [rdi + 12], eax
    cmp  dword ptr undoCount[rip], 64
    jae  2f
    inc  dword ptr undoCount[rip]
2:  mov  dword ptr redoCount[rip], 0
.Lpush_done:
    mov  rbx, [rbp - 8]
    mov  rsi, [rbp - 16]
    mov  rdi, [rbp - 24]
    leave
    ret

UndoStep:
    mov  dword ptr undoTyping[rip], 0
    push rbp
    mov  rbp, rsp
    sub  rsp, 48
    cmp  dword ptr undoCount[rip], 0
    je   .Lundo_done
    mov  dword ptr undoBusy[rip], 1
    mov  eax, undoCount[rip]
    dec  eax
    imul eax, eax, 16
    lea  rbx, undoItems[rip]
    add  rbx, rax
    mov  [rbp - 8], rbx
    mov  ecx, 1
    call PushStackSnapshot
    mov  rbx, [rbp - 8]
    mov  rcx, hEdit[rip]
    mov  edx, WM_SETTEXT
    xor  r8d, r8d
    mov  r9, [rbx]
    call SendMessageW
    mov  rcx, hEdit[rip]
    mov  edx, EM_SETSEL
    mov  r8d, [rbx + 8]
    mov  r9d, [rbx + 12]
    call SendMessageW
    mov  rcx, [rbx]
    call GlobalFree
    dec  dword ptr undoCount[rip]
    mov  dword ptr undoBusy[rip], 0
.Lundo_done:
    leave
    ret
RedoStep:
    mov  dword ptr undoTyping[rip], 0
    push rbp
    mov  rbp, rsp
    sub  rsp, 48
    cmp  dword ptr redoCount[rip], 0
    je   .Lredo_done
    mov  dword ptr undoBusy[rip], 1
    mov  eax, redoCount[rip]
    dec  eax
    imul eax, eax, 16
    lea  rbx, redoItems[rip]
    add  rbx, rax
    mov  [rbp - 8], rbx
    xor  ecx, ecx
    call PushStackSnapshot
    mov  rbx, [rbp - 8]
    mov  rcx, hEdit[rip]
    mov  edx, WM_SETTEXT
    xor  r8d, r8d
    mov  r9, [rbx]
    call SendMessageW
    mov  rcx, hEdit[rip]
    mov  edx, EM_SETSEL
    mov  r8d, [rbx + 8]
    mov  r9d, [rbx + 12]
    call SendMessageW
    mov  rcx, [rbx]
    call GlobalFree
    dec  dword ptr redoCount[rip]
    mov  dword ptr undoBusy[rip], 0
.Lredo_done:
    leave
    ret

// ecx=0 push to undo, ecx=1 push to redo
PushStackSnapshot:
    push rbp
    mov  rbp, rsp
    sub  rsp, 80
    mov  [rbp - 8], rbx
    mov  [rbp - 16], rsi
    mov  [rbp - 24], rdi
    mov  [rbp - 40], ecx
    lea  rdi, undoItems[rip]
    test ecx, ecx
    jz   1f
    lea  rdi, redoItems[rip]
1:  mov  eax, undoCount[rip]
    test ecx, ecx
    jz   2f
    mov  eax, redoCount[rip]
2:  cmp  eax, 64
    jae  .Lstack_done
    imul eax, eax, 16
    add  rdi, rax
    mov  rcx, hEdit[rip]
    call GetWindowTextLengthW
    mov  esi, eax
    lea  rdx, [rsi*2 + 2]
    xor  ecx, ecx
    call GlobalAlloc
    test rax, rax
    jz   .Lstack_done
    mov  [rdi], rax
    mov  rcx, hEdit[rip]
    mov  rdx, rax
    lea  r8d, [rsi + 1]
    call GetWindowTextW
    mov  rcx, hEdit[rip]
    mov  edx, EM_GETSEL
    lea  r8, [rbp - 32]
    lea  r9, [rbp - 36]
    call SendMessageW
    mov  eax, [rbp - 32]
    mov  [rdi + 8], eax
    mov  eax, [rbp - 36]
    mov  [rdi + 12], eax
    cmp  dword ptr [rbp - 40], 0
    jne  3f
    inc  dword ptr undoCount[rip]
    jmp  4f
3:  inc  dword ptr redoCount[rip]
4:
.Lstack_done:
    mov  rbx, [rbp - 8]
    mov  rsi, [rbp - 16]
    mov  rdi, [rbp - 24]
    leave
    ret

// rcx=텍스트, edx=글자 수 -> eax=줄바꿈(CRLF) 수, r8d=마지막 줄의 시작 위치
// ponytail: 바뀔 때마다 처음부터 센다. 64MB 상한에서 버거우면 줄 위치 캐시 추가
CountLines:
    xor  eax, eax
    xor  r8d, r8d
    mov  r9d, 1
1:  cmp  r9d, edx
    jae  3f
    cmp  word ptr [rcx + r9*2], 10
    jne  2f
    cmp  word ptr [rcx + r9*2 - 2], 13
    jne  2f
    inc  eax
    lea  r8d, [r9 + 1]
2:  inc  r9d
    jmp  1b
3:  ret

// 커서·스크롤·내용이 바뀌었으면 줄 번호와 상태 표시줄 갱신
Sync:
    push rbp
    mov  rbp, rsp
    sub  rsp, 96
    mov  [rbp - 8], rbx
    mov  [rbp - 16], rsi
    mov  ecx, EM_GETFIRSTVISIBLELINE
    xor  edx, edx
    xor  r8d, r8d
    call EdMsg
    mov  [rbp - 48], eax
    mov  ecx, EM_GETSEL
    lea  rdx, [rbp - 44]
    xor  r8d, r8d
    call EdMsg
    mov  ecx, 0x000E                    // WM_GETTEXTLENGTH
    xor  edx, edx
    xor  r8d, r8d
    call EdMsg
    mov  [rbp - 40], eax
    mov  ecx, EM_GETLINECOUNT
    xor  edx, edx
    xor  r8d, r8d
    call EdMsg
    mov  [rbp - 36], eax
    mov  rax, [rbp - 48]
    mov  rdx, [rbp - 40]
    cmp  dword ptr gDirty[rip], 0
    jne  1f
    cmp  rax, gState[rip]
    jne  1f
    cmp  rdx, gState[rip + 8]
    je   .Lsy_ret
1:  mov  gState[rip], rax
    mov  gState[rip + 8], rdx
    mov  dword ptr gDirty[rip], 0

    mov  ecx, EM_GETHANDLE
    xor  edx, edx
    xor  r8d, r8d
    call EdMsg
    test rax, rax
    jz   .Lsy_ret
    mov  rsi, rax
    mov  rcx, rax
    call LocalLock
    test rax, rax
    jz   .Lsy_ret
    mov  rbx, rax
    mov  rcx, rax
    mov  edx, [rbp - 44]
    call CountLines
    inc  eax
    mov  gLine[rip], eax
    mov  eax, [rbp - 44]
    sub  eax, r8d
    inc  eax
    mov  gCol[rip], eax
    mov  rcx, rbx
    mov  edx, [rbp - 40]
    call CountLines
    inc  eax
    mov  gTotal[rip], eax
    mov  rcx, rsi
    call LocalUnlock

    mov  eax, gTotal[rip]               // 자릿수가 바뀌면 줄 번호 칸 너비 조정
    xor  ebx, ebx
    mov  ecx, 10
2:  inc  ebx
    xor  edx, edx
    div  ecx
    test eax, eax
    jnz  2b
    cmp  ebx, 3
    jae  3f
    mov  ebx, 3
3:  cmp  ebx, gDigits[rip]
    je   4f
    mov  gDigits[rip], ebx
    call Layout
4:  mov  rcx, hMain[rip]
    xor  edx, edx
    xor  r8d, r8d
    call InvalidateRect
    mov  rcx, hMain[rip]
    call UpdateWindow
.Lsy_ret:
    mov  rbx, [rbp - 8]
    mov  rsi, [rbp - 16]
    leave
    ret

// [줄 번호 | EDIT] / [상태 표시줄] 배치
Layout:
    push rbp
    mov  rbp, rsp
    sub  rsp, 80
    mov  rcx, hMain[rip]
    lea  rdx, [rbp - 16]
    call GetClientRect
    mov  edx, gTextSize[rip]
    imul edx, gDigits[rip]
    add  edx, 12
    xor  eax, eax
    cmp  gShowNum[rip], eax
    cmove edx, eax                      // 꺼져 있으면 너비 0
    mov  gGutter[rip], edx
    mov  rcx, hEdit[rip]
    xor  r8d, r8d
    mov  r9d, [rbp - 8]
    sub  r9d, edx
    mov  eax, [rbp - 4]
    sub  eax, STATUS_H
    mov  [rsp + 32], rax
    mov  qword ptr [rsp + 40], 1
    call MoveWindow
    mov  rcx, hMain[rip]
    xor  edx, edx
    xor  r8d, r8d
    call InvalidateRect
    leave
    ret

// ecx=단계(+확대, -축소)
Zoom:
    push rbp
    mov  rbp, rsp
    sub  rsp, 32
    mov  edx, lf[rip]
    mov  eax, edx
    neg  eax
    cmovs eax, edx                      // 현재 크기의 절댓값
    lea  eax, [rax + rcx*2]
    mov  edx, 8
    cmp  eax, edx
    cmovl eax, edx
    mov  edx, 120
    cmp  eax, edx
    cmovg eax, edx
    neg  eax
    cmp  eax, lf[rip]
    je   1f
    mov  lf[rip], eax
    call ApplyFont
1:  leave
    ret

// lf로 글꼴을 만들어 적용하고 줄 높이·숫자 폭을 잰다
ApplyFont:
    push rbp
    mov  rbp, rsp
    sub  rsp, 64
    mov  [rbp - 8], rbx
    mov  [rbp - 16], rsi
    lea  rcx, lf[rip]
    call CreateFontIndirectW
    test rax, rax
    jz   1f
    mov  rbx, hFont[rip]                // 이전 글꼴
    mov  hFont[rip], rax
    mov  rcx, hEdit[rip]
    mov  edx, WM_SETFONT
    mov  r8, rax
    mov  r9d, 1
    call SendMessageW
    mov  rcx, rbx
    call DeleteObject
    mov  rcx, hMain[rip]
    call GetDC
    mov  rbx, rax
    mov  rcx, rax
    mov  rdx, hFont[rip]
    call SelectObject
    mov  rsi, rax
    mov  rcx, rbx
    lea  rdx, gTm[rip]
    call GetTextMetricsW
    mov  rcx, rbx
    lea  rdx, zeroChar[rip]
    mov  r8d, 1
    lea  r9, gTextSize[rip]
    call GetTextExtentPoint32W
    mov  rcx, rbx
    mov  rdx, rsi
    call SelectObject
    mov  rcx, hMain[rip]
    mov  rdx, rbx
    call ReleaseDC
    call Layout
1:  mov  rbx, [rbp - 8]
    mov  rsi, [rbp - 16]
    leave
    ret

// 줄 번호와 상태 표시줄 그리기. 자동 줄바꿈으로 이어진 줄에는 번호를 붙이지 않는다
PaintMain:
    push rbp
    mov  rbp, rsp
    sub  rsp, 256
    mov  [rbp - 8], rbx
    mov  [rbp - 16], rsi
    mov  [rbp - 24], rdi
    mov  [rbp - 32], r12
    mov  [rbp - 40], r13
    mov  rcx, hMain[rip]
    lea  rdx, [rbp - 160]               // PAINTSTRUCT
    call BeginPaint
    mov  [rbp - 56], rax                // HDC
    mov  rcx, hMain[rip]
    lea  rdx, [rbp - 192]               // 클라이언트 영역
    call GetClientRect
    mov  r13d, [rbp - 180]
    sub  r13d, STATUS_H                 // 상태 표시줄 위쪽
    mov  rcx, [rbp - 56]
    mov  rdx, hFont[rip]
    call SelectObject
    mov  rcx, [rbp - 56]
    mov  edx, 0x808080
    call SetTextColor
    mov  rcx, [rbp - 56]
    mov  edx, 0xF0F0F0
    call SetBkColor
    mov  rcx, [rbp - 56]
    mov  edx, 2                         // TA_RIGHT
    call SetTextAlign
    cmp  dword ptr gShowNum[rip], 0
    je   .Lpt_status

    mov  ecx, EM_GETHANDLE
    xor  edx, edx
    xor  r8d, r8d
    call EdMsg
    mov  [rbp - 64], rax
    test rax, rax
    jz   .Lpt_status
    mov  rcx, rax
    call LocalLock
    test rax, rax
    jz   .Lpt_status
    mov  rbx, rax
    mov  ecx, EM_GETRECT
    xor  edx, edx
    lea  r8, [rbp - 176]
    call EdMsg
    mov  edi, [rbp - 172]               // 첫 줄의 y
    mov  ecx, EM_GETFIRSTVISIBLELINE
    xor  edx, edx
    xor  r8d, r8d
    call EdMsg
    mov  esi, eax
    mov  ecx, EM_LINEINDEX
    mov  edx, esi
    xor  r8d, r8d
    call EdMsg
    mov  r12d, eax
    mov  rcx, rbx
    mov  edx, eax
    call CountLines
    cmp  r8d, r12d                      // 첫 화면 줄이 이어진 줄이면 그 번호는 이미 지나갔다
    setne cl
    movzx r12d, cl
    add  r12d, eax

.Lpt_row:
    cmp  edi, r13d
    jge  .Lpt_unlock
    mov  dword ptr [rbp - 72], 0
    mov  ecx, EM_LINEINDEX
    mov  edx, esi
    xor  r8d, r8d
    call EdMsg
    cmp  eax, -1
    je   2f
    mov  eax, eax
    test eax, eax
    jz   1f
    cmp  word ptr [rbx + rax*2 - 2], 10
    jne  2f
1:  inc  r12d
    lea  rcx, gBuf[rip]
    lea  rdx, fmtNum[rip]
    mov  r8d, r12d
    call wsprintfW
    mov  [rbp - 72], eax
2:  mov  dword ptr [rbp - 176], 0
    mov  [rbp - 172], edi
    mov  eax, gGutter[rip]
    mov  [rbp - 168], eax
    lea  edx, [rax - 6]
    mov  eax, edi
    add  eax, gTm[rip]
    cmp  eax, r13d
    cmovg eax, r13d
    mov  [rbp - 164], eax
    mov  r8d, edi
    call .Lpt_text
    inc  esi
    add  edi, gTm[rip]
    jmp  .Lpt_row
.Lpt_unlock:
    mov  rcx, [rbp - 64]
    call LocalUnlock

.Lpt_status:
    mov  ecx, DEFAULT_GUI_FONT
    call GetStockObject
    mov  rcx, [rbp - 56]
    mov  rdx, rax
    call SelectObject
    mov  rcx, [rbp - 56]
    mov  edx, 0x404040
    call SetTextColor
    mov  rcx, [rbp - 56]
    mov  edx, 0xE4E4E4
    call SetBkColor
    mov  rcx, [rbp - 56]
    xor  edx, edx
    call SetTextAlign
    lea  rcx, gBuf[rip]
    lea  rdx, gFmt[rip]
    mov  r8d, gLine[rip]
    mov  r9d, gCol[rip]
    mov  eax, gTotal[rip]
    mov  [rsp + 32], rax
    mov  r10d, lf[rip]
    mov  eax, r10d
    neg  eax
    cmovs eax, r10d
    mov  [rsp + 40], rax
    call wsprintfW
    mov  [rbp - 72], eax
    mov  dword ptr [rbp - 176], 0
    mov  [rbp - 172], r13d
    mov  eax, [rbp - 184]
    mov  [rbp - 168], eax
    mov  eax, [rbp - 180]
    mov  [rbp - 164], eax
    mov  edx, 8
    lea  r8d, [r13 + 5]
    call .Lpt_text
    mov  rcx, hMain[rip]
    lea  rdx, [rbp - 160]
    call EndPaint
    mov  rbx, [rbp - 8]
    mov  rsi, [rbp - 16]
    mov  rdi, [rbp - 24]
    mov  r12, [rbp - 32]
    mov  r13, [rbp - 40]
    leave
    ret

// edx=x, r8d=y, 사각형 [rbp-176], 글자 gBuf, 글자 수 [rbp-72]
.Lpt_text:
    sub  rsp, 72
    mov  rcx, [rbp - 56]
    mov  r9d, 6                         // ETO_OPAQUE | ETO_CLIPPED
    lea  rax, [rbp - 176]
    mov  [rsp + 32], rax
    lea  rax, gBuf[rip]
    mov  [rsp + 40], rax
    mov  eax, [rbp - 72]
    mov  [rsp + 48], rax
    mov  qword ptr [rsp + 56], 0
    call ExtTextOutW
    add  rsp, 72
    ret
