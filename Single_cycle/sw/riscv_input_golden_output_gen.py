# RISC-V RV32I assembler + golden trace generator for this core

import argparse
import random
import re
from pathlib import Path

# Register name -> number (x0..x31 plus ABI names)
REGS = {
    **{f'x{i}': i for i in range(32)},
    'zero': 0, 'ra': 1, 'sp': 2, 'gp': 3, 'tp': 4,
    't0': 5, 't1': 6, 't2': 7,
    's0': 8, 'fp': 8, 's1': 9,
    'a0': 10, 'a1': 11, 'a2': 12, 'a3': 13, 'a4': 14, 'a5': 15, 'a6': 16, 'a7': 17,
    's2': 18, 's3': 19, 's4': 20, 's5': 21, 's6': 22, 's7': 23, 's8': 24, 's9': 25, 's10': 26, 's11': 27,
    't3': 28, 't4': 29, 't5': 30, 't6': 31
}

# Instruction metadata: mapping mnemonic -> (fmt, opcode_bin, funct3, funct7)
INST = {
    # R-type
    'add': ('R', 0b0110011, 0b000, 0b0000000),
    'sub': ('R', 0b0110011, 0b000, 0b0100000),
    'sll': ('R', 0b0110011, 0b001, 0b0000000),
    'slt': ('R', 0b0110011, 0b010, 0b0000000),
    'sltu':('R', 0b0110011, 0b011, 0b0000000),
    'xor': ('R', 0b0110011, 0b100, 0b0000000),
    'srl': ('R', 0b0110011, 0b101, 0b0000000),
    'sra': ('R', 0b0110011, 0b101, 0b0100000),
    'or':  ('R', 0b0110011, 0b110, 0b0000000),
    'and': ('R', 0b0110011, 0b111, 0b0000000),

    # I-type (arith/logical, loads, jalr)
    'addi':('I', 0b0010011, 0b000, None),
    'slti':('I', 0b0010011, 0b010, None),
    'sltiu':('I',0b0010011, 0b011, None),
    'xori':('I', 0b0010011, 0b100, None),
    'ori': ('I', 0b0010011, 0b110, None),
    'andi':('I', 0b0010011, 0b111, None),
    'slli':('Ish',0b0010011, 0b001, 0b0000000),
    'srli':('Ish',0b0010011, 0b101, 0b0000000),
    'srai':('Ish',0b0010011, 0b101, 0b0100000),

    'lb':  ('Iload',0b0000011, 0b000, None),
    'lh':  ('Iload',0b0000011, 0b001, None),
    'lw':  ('Iload',0b0000011, 0b010, None),
    'lbu': ('Iload',0b0000011, 0b100, None),
    'lhu': ('Iload',0b0000011, 0b101, None),

    'jalr':('Ijalr',0b1100111,0b000, None),

    # S-type
    'sb': ('S', 0b0100011, 0b000, None),
    'sh': ('S', 0b0100011, 0b001, None),
    'sw': ('S', 0b0100011, 0b010, None),

    # B-type
    'beq': ('B', 0b1100011, 0b000, None),
    'bne': ('B', 0b1100011, 0b001, None),
    'blt': ('B', 0b1100011, 0b100, None),
    'bge': ('B', 0b1100011, 0b101, None),
    'bltu':('B', 0b1100011, 0b110, None),
    'bgeu':('B', 0b1100011, 0b111, None),

    # U-type
    'lui': ('U', 0b0110111, None, None),
    'auipc':('U', 0b0010111, None, None),

    # J-type
    'jal': ('J', 0b1101111, None, None),
}

# helpers

def regnum(r):
    r = r.strip()
    if r in REGS:
        return REGS[r]
    raise ValueError(f"Unknown register: {r}")

def parse_imm(s):
    s = s.strip()
    if s.lower().startswith('0x'):
        return int(s, 16)
    if s.startswith('-0x') or s.startswith('-0X'):
        return -int(s[1:], 16)
    return int(s, 0)

def mask(val, bits):
    return val & ((1 << bits) - 1)

# encoders

def encode_R(funct7, rs2, rs1, funct3, rd, opcode):
    return (funct7 & 0x7f) << 25 | (rs2 & 0x1f) << 20 | (rs1 & 0x1f) << 15 | (funct3 & 0x7) << 12 | (rd & 0x1f) << 7 | (opcode & 0x7f)

def encode_I(imm, rs1, funct3, rd, opcode):
    imm12 = mask(imm, 12)
    return (imm12 << 20) | (rs1 & 0x1f) << 15 | (funct3 & 0x7) << 12 | (rd & 0x1f) << 7 | (opcode & 0x7f)

def encode_I_shift(shamt, funct7, rs1, funct3, rd, opcode):
    sh = mask(shamt, 5)
    return (funct7 & 0x7f) << 25 | (sh & 0x1f) << 20 | (rs1 & 0x1f) << 15 | (funct3 & 0x7) << 12 | (rd & 0x1f) << 7 | (opcode & 0x7f)

def encode_S(imm, rs2, rs1, funct3, opcode):
    imm12 = mask(imm, 12)
    imm11_5 = (imm12 >> 5) & 0x7f
    imm4_0 = imm12 & 0x1f
    return (imm11_5 << 25) | (rs2 & 0x1f) << 20 | (rs1 & 0x1f) << 15 | (funct3 & 0x7) << 12 | (imm4_0 << 7) | (opcode & 0x7f)

def encode_B(imm, rs2, rs1, funct3, opcode):
    imm13 = mask(imm, 13)
    bit12 = (imm13 >> 12) & 0x1
    bits10_5 = (imm13 >> 5) & 0x3f
    bits4_1 = (imm13 >> 1) & 0xF
    bit11 = (imm13 >> 11) & 0x1
    return (bit12 << 31) | (bits10_5 << 25) | (rs2 & 0x1f) << 20 | (rs1 & 0x1f) << 15 | (funct3 & 0x7) << 12 | (bits4_1 << 8) | (bit11 << 7) | (opcode & 0x7f)

def encode_U(imm, rd, opcode):
    imm20 = mask(imm, 20)
    return (imm20 << 12) | (rd & 0x1f) << 7 | (opcode & 0x7f)

def encode_J(imm, rd, opcode):
    imm21 = mask(imm, 21)
    bit20 = (imm21 >> 20) & 0x1
    bits10_1 = (imm21 >> 1) & 0x3ff
    bit11 = (imm21 >> 11) & 0x1
    bits19_12 = (imm21 >> 12) & 0xff
    return (bit20 << 31) | (bits19_12 << 12) | (bit11 << 20) | (bits10_1 << 21) | (rd & 0x1f) << 7 | (opcode & 0x7f)

# assembler

def assemble_line(line, labels=None, pc=0):
    line = line.split('#', 1)[0].strip()
    if not line:
        return None

    m = re.match(r'^\s*([a-zA-Z0-9_.]+)\s*(.*)$', line)
    if not m:
        raise ValueError("Cannot parse line")

    mnemonic = m.group(1).lower()
    ops = m.group(2).strip()
    operands = [o.strip() for o in re.split(r',(?![^()]*\))', ops)] if ops else []

    if mnemonic not in INST:
        raise ValueError(f"Unsupported instruction: {mnemonic}")

    fmt, opcode, funct3, funct7 = INST[mnemonic]

    def imm_from_token(tok):
        if labels and tok in labels:
            return labels[tok] - pc
        return parse_imm(tok)

    if fmt == 'R':
        rd = regnum(operands[0]); rs1 = regnum(operands[1]); rs2 = regnum(operands[2])
        return encode_R(funct7, rs2, rs1, funct3, rd, opcode)

    if fmt == 'I':
        rd = regnum(operands[0]); rs1 = regnum(operands[1]); imm = imm_from_token(operands[2])
        return encode_I(imm, rs1, funct3, rd, opcode)

    if fmt == 'Ish':
        rd = regnum(operands[0]); rs1 = regnum(operands[1]); imm = imm_from_token(operands[2])
        return encode_I_shift(imm & 0x1f, funct7, rs1, funct3, rd, opcode)

    if fmt == 'Iload':
        rd = regnum(operands[0])
        m = re.match(r'(-?0x[0-9a-fA-F]+|-?\d+)\s*\(\s*([^\)]+)\s*\)', operands[1])
        if not m:
            raise ValueError("Load operand must be imm(reg)")
        imm = imm_from_token(m.group(1)); rs1 = regnum(m.group(2))
        return encode_I(imm, rs1, funct3, rd, opcode)

    if fmt == 'Ijalr':
        rd = regnum(operands[0])
        m = re.match(r'(-?0x[0-9a-fA-F]+|-?\d+)\s*\(\s*([^\)]+)\s*\)', operands[1])
        if m:
            imm = imm_from_token(m.group(1)); rs1 = regnum(m.group(2))
        else:
            parts = [p.strip() for p in operands[1].split(',')]
            if len(parts) == 2:
                rs1 = regnum(parts[0]); imm = imm_from_token(parts[1])
            else:
                raise ValueError("jalr operand format")
        return encode_I(imm, rs1, funct3, rd, opcode)

    if fmt == 'S':
        rs2 = regnum(operands[0])
        m = re.match(r'(-?0x[0-9a-fA-F]+|-?\d+)\s*\(\s*([^\)]+)\s*\)', operands[1])
        if not m:
            raise ValueError("Store operand must be rs2, imm(rs1)")
        imm = imm_from_token(m.group(1)); rs1 = regnum(m.group(2))
        return encode_S(imm, rs2, rs1, funct3, opcode)

    if fmt == 'B':
        rs1 = regnum(operands[0]); rs2 = regnum(operands[1]); imm = imm_from_token(operands[2])
        return encode_B(imm, rs2, rs1, funct3, opcode)

    if fmt == 'U':
        rd = regnum(operands[0]); imm = imm_from_token(operands[1])
        return encode_U(imm >> 12, rd, opcode)

    if fmt == 'J':
        rd = regnum(operands[0]); imm = imm_from_token(operands[1])
        return encode_J(imm, rd, opcode)

    raise ValueError("Unimplemented format")


def assemble_program(lines):
    labels = {}
    pc = 0
    cleaned = []
    for raw in lines:
        line = raw.split('#', 1)[0].strip()
        if not line:
            continue
        if line.endswith(':'):
            labels[line[:-1]] = pc
            continue
        cleaned.append(line)
        pc += 4

    words = []
    pc = 0
    for line in cleaned:
        word = assemble_line(line, labels=labels, pc=pc)
        if word is not None:
            words.append(word)
            pc += 4
    return words, cleaned


# ensure registers are defined before use (by rd write)
def ensure_defined(lines):
    defined = {0}
    out = []
    for raw in lines:
        line = raw.split('#', 1)[0].strip()
        if not line:
            continue
        if line.endswith(':'):
            out.append(line)
            continue

        m = re.match(r'^\s*([a-zA-Z0-9_.]+)\s*(.*)$', line)
        if not m:
            out.append(raw)
            continue
        mnemonic = m.group(1).lower()
        ops = m.group(2).strip()
        operands = [o.strip() for o in re.split(r',(?![^()]*\))', ops)] if ops else []

        if mnemonic not in INST:
            out.append(raw)
            continue

        fmt, opcode, funct3, funct7 = INST[mnemonic]

        reads = []
        writes = []

        try:
            if fmt == 'R':
                rd = regnum(operands[0]); rs1 = regnum(operands[1]); rs2 = regnum(operands[2])
                reads = [rs1, rs2]; writes = [rd]
            elif fmt == 'I' or fmt == 'Ish':
                rd = regnum(operands[0]); rs1 = regnum(operands[1])
                reads = [rs1]; writes = [rd]
            elif fmt == 'Iload':
                rd = regnum(operands[0])
                m2 = re.match(r'(-?0x[0-9a-fA-F]+|-?\d+)\s*\(\s*([^\)]+)\s*\)', operands[1])
                if m2:
                    rs1 = regnum(m2.group(2))
                    reads = [rs1]; writes = [rd]
            elif fmt == 'Ijalr':
                rd = regnum(operands[0])
                m2 = re.match(r'(-?0x[0-9a-fA-F]+|-?\d+)\s*\(\s*([^\)]+)\s*\)', operands[1])
                if m2:
                    rs1 = regnum(m2.group(2))
                else:
                    parts = [p.strip() for p in operands[1].split(',')]
                    rs1 = regnum(parts[0])
                reads = [rs1]; writes = [rd]
            elif fmt == 'S':
                rs2 = regnum(operands[0])
                m2 = re.match(r'(-?0x[0-9a-fA-F]+|-?\d+)\s*\(\s*([^\)]+)\s*\)', operands[1])
                if m2:
                    rs1 = regnum(m2.group(2))
                    reads = [rs1, rs2]
            elif fmt == 'B':
                rs1 = regnum(operands[0]); rs2 = regnum(operands[1])
                reads = [rs1, rs2]
            elif fmt == 'U':
                rd = regnum(operands[0])
                writes = [rd]
            elif fmt == 'J':
                rd = regnum(operands[0])
                writes = [rd]
        except Exception:
            out.append(raw)
            continue

        for r in reads:
            if r not in defined and r != 0:
                out.append(f"addi x{r}, x0, {r}")
                defined.add(r)

        out.append(raw)
        for w in writes:
            if w != 0:
                defined.add(w)

    return out

# decoder and simulator matching RTL

def decode_controls(opcode):
    if opcode == 0b0110011:  # R
        return 0, 0b000, 0, 1, 0, 0, 0, 0b10
    if opcode == 0b0000011:  # Load
        return 1, 0b000, 1, 1, 1, 0, 0, 0b00
    if opcode == 0b0100011:  # Store
        return 1, 0b001, 0, 0, 0, 1, 0, 0b00
    if opcode == 0b1100011:  # Branch
        return 0, 0b010, 0, 0, 0, 0, 0, 0b01
    if opcode == 0b0010011:  # I-type ALU
        return 1, 0b000, 0, 1, 0, 0, 0, 0b11
    if opcode == 0b1101111:  # JAL
        return 0, 0b011, 0, 1, 0, 0, 1, 0b00
    if opcode == 0b1100111:  # JALR
        return 1, 0b000, 0, 1, 0, 0, 1, 0b00
    if opcode == 0b0110111:  # LUI
        return 1, 0b100, 0, 1, 0, 0, 0, 0b00
    if opcode == 0b0010111:  # AUIPC
        return 1, 0b100, 0, 1, 0, 0, 0, 0b00
    return 0, 0b000, 0, 0, 0, 0, 0, 0b00


def decode_alu(ALUOp, funct3, funct7_5):
    if ALUOp == 0b00:
        return 0b0010
    if ALUOp == 0b01:
        return 0b0110
    if ALUOp == 0b10:
        key = (funct7_5 << 3) | funct3
        return {
            0b0000: 0b0010,
            0b1000: 0b0110,
            0b0111: 0b0000,
            0b0110: 0b0001,
            0b0100: 0b0011,
            0b0001: 0b0100,
            0b0101: 0b0101,
            0b0010: 0b0111,
            0b0011: 0b1001,
            0b1101: 0b1101,
        }.get(key, 0b1111)
    if ALUOp == 0b11:
        if funct3 == 0b000:
            return 0b0010
        if funct3 == 0b010:
            return 0b0111
        if funct3 == 0b011:
            return 0b1001
        if funct3 == 0b100:
            return 0b0011
        if funct3 == 0b110:
            return 0b0001
        if funct3 == 0b111:
            return 0b0000
        if funct3 == 0b001:
            return 0b0100
        if funct3 == 0b101:
            return 0b1101 if funct7_5 else 0b0101
        return 0b1111
    return 0b1111


def imm_gen(instr, immsrc):
    bit31 = (instr >> 31) & 1
    def signext(val, bits):
        if val & (1 << (bits - 1)):
            return val | (-1 << bits)
        return val
    if immsrc == 0b000:  # I
        imm = (instr >> 20) & 0xfff
        return signext(imm, 12)
    if immsrc == 0b001:  # S
        imm = ((instr >> 25) << 5) | ((instr >> 7) & 0x1f)
        return signext(imm, 12)
    if immsrc == 0b010:  # B
        imm = ((instr >> 31) & 1) << 12 | ((instr >> 7) & 1) << 11 | ((instr >> 25) & 0x3f) << 5 | ((instr >> 8) & 0xf) << 1
        return signext(imm, 13)
    if immsrc == 0b011:  # J
        imm = ((instr >> 31) & 1) << 20 | ((instr >> 12) & 0xff) << 12 | ((instr >> 20) & 1) << 11 | ((instr >> 21) & 0x3ff) << 1
        return signext(imm, 21)
    if immsrc == 0b100:  # U
        return (instr & 0xfffff000)
    return 0


def alu_op(ctrl, a, b):
    if ctrl == 0b0010:
        return (a + b) & 0xffffffff
    if ctrl == 0b0110:
        return (a - b) & 0xffffffff
    if ctrl == 0b0000:
        return a & b
    if ctrl == 0b0001:
        return a | b
    if ctrl == 0b0011:
        return a ^ b
    if ctrl == 0b0100:
        return (a << (b & 0x1f)) & 0xffffffff
    if ctrl == 0b0101:
        return (a >> (b & 0x1f)) & 0xffffffff
    if ctrl == 0b0111:
        return 1 if to_signed(a) < to_signed(b) else 0
    if ctrl == 0b1001:
        return 1 if a < b else 0
    if ctrl == 0b1101:
        return (to_signed(a) >> (b & 0x1f)) & 0xffffffff
    return 0


def to_signed(x):
    x &= 0xffffffff
    return x if x < 0x80000000 else x - 0x100000000


def wr_strb_for(funct3, alu_result):
    if funct3 == 0b000:  # SB
        return [0x1, 0x2, 0x4, 0x8][alu_result & 0x3]
    if funct3 == 0b001:  # SH
        return 0x3 if ((alu_result >> 1) & 1) == 0 else 0xC
    if funct3 == 0b010:  # SW
        return 0xF
    return 0


def simulate(words, max_cycles=100, mem_size=1024):
    regs = [0] * 32
    dmem = [0] * mem_size
    pc = 0
    trace = []
    for cycle in range(max_cycles):
        if pc // 4 >= len(words):
            break
        instr = words[pc // 4]
        opcode = instr & 0x7f
        funct3 = (instr >> 12) & 0x7
        funct7_5 = (instr >> 30) & 0x1
        rs1 = (instr >> 15) & 0x1f
        rs2 = (instr >> 20) & 0x1f
        rd = (instr >> 7) & 0x1f

        ALUSrc, imm_src, MemtoReg, RegWrite, MemRead, MemWrite, Jump, ALUOp = decode_controls(opcode)
        imm_ext = imm_gen(instr, imm_src) & 0xffffffff
        rs1_data = regs[rs1]
        rs2_data = regs[rs2]

        alu_in2 = imm_ext if ALUSrc else rs2_data
        ALU_Ctrl = decode_alu(ALUOp, funct3, funct7_5)
        alu_result = alu_op(ALU_Ctrl, rs1_data, alu_in2)

        # branch
        branch = (opcode == 0b1100011)
        branch_taken = False
        if branch:
            if funct3 == 0b000: branch_taken = (rs1_data == rs2_data)
            elif funct3 == 0b001: branch_taken = (rs1_data != rs2_data)
            elif funct3 == 0b100: branch_taken = (to_signed(rs1_data) < to_signed(rs2_data))
            elif funct3 == 0b101: branch_taken = (to_signed(rs1_data) >= to_signed(rs2_data))
            elif funct3 == 0b110: branch_taken = (rs1_data < rs2_data)
            elif funct3 == 0b111: branch_taken = (rs1_data >= rs2_data)

        pc_plus4 = (pc + 4) & 0xffffffff
        jalr_target = Jump and (imm_src == 0)
        pc_target = ((rs1_data + imm_ext) & 0xfffffffe) if jalr_target else ((pc + imm_ext) & 0xffffffff)
        pc_next = pc_target if (branch_taken or Jump) else pc_plus4

        word_addr = (alu_result >> 2) & (mem_size - 1)
        rd_data = dmem[word_addr]

        # load extension
        load_byte = (rd_data >> ((alu_result & 0x3) * 8)) & 0xff
        load_half = (rd_data >> ((alu_result & 0x2) * 8)) & 0xffff
        if funct3 == 0b000:
            load_ext = (load_byte | (-1 << 8)) & 0xffffffff if (load_byte & 0x80) else load_byte
        elif funct3 == 0b001:
            load_ext = (load_half | (-1 << 16)) & 0xffffffff if (load_half & 0x8000) else load_half
        elif funct3 == 0b100:
            load_ext = load_byte
        elif funct3 == 0b101:
            load_ext = load_half
        else:
            load_ext = rd_data

        wr_strb = wr_strb_for(funct3, alu_result)

        # writeback value
        wb_data = load_ext if MemtoReg else (pc_plus4 if Jump else alu_result)

        # memory write
        if MemWrite:
            if wr_strb & 0x1:
                dmem[word_addr] = (dmem[word_addr] & 0xffffff00) | (rs2_data & 0xff)
            if wr_strb & 0x2:
                dmem[word_addr] = (dmem[word_addr] & 0xffff00ff) | ((rs2_data & 0xff00) )
            if wr_strb & 0x4:
                dmem[word_addr] = (dmem[word_addr] & 0xff00ffff) | ((rs2_data & 0xff0000) )
            if wr_strb & 0x8:
                dmem[word_addr] = (dmem[word_addr] & 0x00ffffff) | ((rs2_data & 0xff000000) )

        # register write
        if RegWrite and rd != 0:
            regs[rd] = wb_data & 0xffffffff

        trace.append({
            'cycle': cycle,
            'pc': pc,
            'instr': instr,
            'imm_ext': imm_ext,
            'ALU_Ctrl': ALU_Ctrl,
            'RegWrite': RegWrite,
            'MemRead': MemRead,
            'MemWrite': MemWrite,
            'MemtoReg': MemtoReg,
            'Jump': Jump,
            'alu_result': alu_result,
            'wr_strb': wr_strb,
            'rd_data': rd_data,
            'wb_data': wb_data,
            'pc_next': pc_next,
        })

        pc = pc_next

    return trace

# test generators

def gen_full():
    lines = [
        "addi x1, x0, 5",
        "addi x2, x0, 10",
        "add x3, x1, x2",
        "sub x4, x2, x1",
        "and x5, x1, x2",
        "or x6, x1, x2",
        "xor x7, x1, x2",
        "sll x8, x1, x2",
        "srl x9, x2, x1",
        "sra x10, x2, x1",
        "slt x11, x1, x2",
        "sltu x12, x1, x2",
        "addi x13, x1, -1",
        "slti x14, x1, 6",
        "sltiu x15, x1, 6",
        "xori x16, x1, 0xFF",
        "ori x17, x1, 0x0F",
        "andi x18, x1, 0x0F",
        "slli x19, x1, 3",
        "srli x20, x2, 1",
        "srai x21, x2, 1",
        "sw x2, 0(x0)",
        "sb x1, 1(x0)",
        "sh x2, 2(x0)",
        "lw x22, 0(x0)",
        "lb x23, 1(x0)",
        "lh x24, 2(x0)",
        "lbu x25, 1(x0)",
        "lhu x26, 2(x0)",
        "beq x1, x1, label_taken",
        "addi x27, x0, 1",
        "label_taken:",
        "bne x1, x1, label_not_taken",
        "addi x28, x0, 2",
        "label_not_taken:",
        "jal x0, label_jump",
        "addi x29, x0, 3",
        "label_jump:",
        "addi x30, x0, 64",
        "jalr x0, 0(x30)",
        "addi x31, x0, 4",
        "lui x5, 0x10000",
        "auipc x6, 0x10000",
        "addi x0, x0, 0",
        "addi x0, x0, 0",
        "addi x0, x0, 0",
    ]
    return lines


def gen_random(n=20):
    ops = ['add','sub','and','or','xor','sll','srl','sra','slt','sltu',
           'addi','slti','sltiu','xori','ori','andi','slli','srli','srai',
           'lw','sw','lb','lh','lbu','lhu','sb','sh',
           'beq','bne','blt','bge','bltu','bgeu',
           'jal','jalr','lui','auipc']
    lines = ["addi x1, x0, 5", "addi x2, x0, 10"]
    for _ in range(n):
        op = random.choice(ops)
        rd = f"x{random.randint(1,31)}"
        rs1 = f"x{random.randint(0,31)}"
        rs2 = f"x{random.randint(0,31)}"
        imm = random.randint(-16, 16)
        sh = random.randint(0, 31)
        if op in ['add','sub','and','or','xor','sll','srl','sra','slt','sltu']:
            lines.append(f"{op} {rd}, {rs1}, {rs2}")
        elif op in ['addi','slti','sltiu','xori','ori','andi']:
            lines.append(f"{op} {rd}, {rs1}, {imm}")
        elif op in ['slli','srli','srai']:
            lines.append(f"{op} {rd}, {rs1}, {sh}")
        elif op in ['lw','lb','lh','lbu','lhu']:
            lines.append(f"{op} {rd}, {imm & 0x3f}({rs1})")
        elif op in ['sw','sb','sh']:
            lines.append(f"{op} {rs2}, {imm & 0x3f}({rs1})")
        elif op in ['beq','bne','blt','bge','bltu','bgeu']:
            lines.append(f"{op} {rs1}, {rs2}, 4")
        elif op == 'jal':
            lines.append(f"jal {rd}, 4")
        elif op == 'jalr':
            lines.append(f"jalr {rd}, 0({rs1})")
        elif op in ['lui','auipc']:
            lines.append(f"{op} {rd}, 0x10000")
    return lines


def gen_edge():
    lines = [
        "addi x1, x0, -1",
        "addi x2, x0, 1",
        "slt x3, x1, x2",   # signed
        "sltu x4, x1, x2",  # unsigned
        "slli x5, x2, 31",
        "srli x6, x5, 31",
        "srai x7, x5, 31",
        "sw x1, 0(x0)",
        "sb x2, 1(x0)",
        "sh x2, 2(x0)",
        "lb x8, 1(x0)",
        "lbu x9, 1(x0)",
        "lh x10, 2(x0)",
        "lhu x11, 2(x0)",
        "beq x2, x2, label_taken",
        "addi x12, x0, 1",
        "label_taken:",
        "bne x2, x2, label_not_taken",
        "addi x13, x0, 2",
        "label_not_taken:",
        "jal x0, label_j",
        "addi x14, x0, 3",
        "label_j:",
        "addi x15, x0, 16",
        "jalr x0, 0(x15)",
        "addi x16, x0, 4",
    ]
    return lines


def write_hex(words, path):
    with open(path, 'w', encoding='ascii') as f:
        for w in words:
            f.write(f"{w:08x}\n")


def write_trace(trace, path):
    header = [
        'cycle','pc','instr','imm_ext','ALU_Ctrl','RegWrite','MemRead','MemWrite',
        'MemtoReg','Jump','alu_result','wr_strb','rd_data','wb_data','pc_next'
    ]
    with open(path, 'w', encoding='ascii') as f:
        f.write(','.join(header) + '\n')
        for t in trace:
            # mark don't-care fields with X when not valid in this core
            wr_strb_str = f"0x{t['wr_strb']:01x}" if t['MemWrite'] else "0xx"
            rd_data_str = f"0x{t['rd_data']:08x}" if t['MemRead'] else "0xxxxxxxxx"
            row = [
                t['cycle'],
                f"0x{t['pc']:08x}",
                f"0x{t['instr']:08x}",
                f"0x{t['imm_ext'] & 0xffffffff:08x}",
                f"0x{t['ALU_Ctrl']:01x}",
                t['RegWrite'],
                t['MemRead'],
                t['MemWrite'],
                t['MemtoReg'],
                t['Jump'],
                f"0x{t['alu_result']:08x}",
                wr_strb_str,
                rd_data_str,
                f"0x{t['wb_data']:08x}",
                f"0x{t['pc_next']:08x}",
            ]
            f.write(','.join(map(str, row)) + '\n')


def main():
    parser = argparse.ArgumentParser(description='RV32I asm + golden generator')
    parser.add_argument('--test', choices=['full','random','edge','custom'], default='full')
    parser.add_argument('--max-cycles', type=int, default=100)
    parser.add_argument('--random-count', type=int, default=20)
    parser.add_argument('--input', type=str, help='Custom .S file')
    parser.add_argument('--out-dir', type=str, default='sim/tb')
    args = parser.parse_args()

    if args.test == 'custom':
        if not args.input:
            raise SystemExit('custom test requires --input')
        lines = Path(args.input).read_text(encoding='ascii').splitlines()
    elif args.test == 'random':
        lines = gen_random(args.random_count)
    elif args.test == 'edge':
        lines = gen_edge()
    else:
        lines = gen_full()

    lines = ensure_defined(lines)
    words, cleaned = assemble_program(lines)

    out_dir = Path(args.out_dir)
    out_dir.mkdir(parents=True, exist_ok=True)
    asm_path = out_dir / 'program.S'
    hex_path = out_dir / 'riscv_test.hex'
    trace_path = out_dir / 'golden_trace.csv'

    asm_path.write_text('\n'.join(cleaned) + '\n', encoding='ascii')
    write_hex(words, hex_path)

    trace = simulate(words, max_cycles=args.max_cycles)
    write_trace(trace, trace_path)

    print(f"Wrote: {asm_path}")
    print(f"Wrote: {hex_path}")
    print(f"Wrote: {trace_path}")


if __name__ == '__main__':
    main()
