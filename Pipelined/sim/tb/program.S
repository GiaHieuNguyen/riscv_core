addi x1, x0, 5
addi x2, x0, 10
add x3, x1, x2
sub x4, x2, x1
and x5, x1, x2
or x6, x1, x2
xor x7, x1, x2
sll x8, x1, x2
srl x9, x2, x1
sra x10, x2, x1
slt x11, x1, x2
sltu x12, x1, x2
addi x13, x1, -1
slti x14, x1, 6
sltiu x15, x1, 6
xori x16, x1, 0xFF
ori x17, x1, 0x0F
andi x18, x1, 0x0F
slli x19, x1, 3
srli x20, x2, 1
srai x21, x2, 1
sw x2, 0(x0)
sb x1, 1(x0)
sh x2, 2(x0)
lw x22, 0(x0)
lb x23, 1(x0)
lh x24, 2(x0)
lbu x25, 1(x0)
lhu x26, 2(x0)
beq x1, x1, label_taken
addi x27, x0, 1
bne x1, x1, label_not_taken
addi x28, x0, 2
jal x0, label_jump
addi x29, x0, 3
addi x30, x0, 64
jalr x0, 0(x30)
addi x31, x0, 4
lui x5, 0x10000
auipc x6, 0x10000
addi x0, x0, 0
addi x0, x0, 0
addi x0, x0, 0
