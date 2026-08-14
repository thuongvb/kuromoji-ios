//
//  Swift port of Kuromoji (Java), Copyright © 2010-2018 Atilika Inc. and contributors.
//  Modified from the original -- see NOTICE.md for the statement of changes.
//  Licensed under the Apache License, Version 2.0. See LICENSE.md.
//

import Foundation
import Kuromoji

/// Serialises FST states into the byte layout ``FST`` reads.
///
/// States are appended as they are frozen, so the buffer ends with the start
/// state -- which is why lookup walks it from the end backwards.
final class FSTCompiler {

    private let output = DataOutput()
    private var written = 0

    var bytes: [UInt8] { output.bytes }

    func compileState(_ state: FSTState) {
        guard state.targetJumpAddress == -1 else { return }

        let jumpBytes = maxJumpAddressBytes(state)
        let outputBytes = maxOutputBytes(state)

        writeStateArcs(state, outputBytes, jumpBytes)
        writeStateType(state, outputBytes, jumpBytes)

        // The last byte written doubles as the state's address, because the
        // FST is evaluated backwards.
        state.targetJumpAddress = written - 1
    }

    private func writeStateType(_ state: FSTState, _ outputBytes: Int, _ jumpBytes: Int) {
        var stateType = state.isFinal ? FST.stateTypeAccept : FST.stateTypeMatch

        stateType |= UInt8(jumpBytes - 1)
        stateType |= UInt8(outputBytes << 3)

        output.writeByte(stateType)
        written += 1
    }

    private func writeStateArcs(_ state: FSTState, _ outputBytes: Int, _ jumpBytes: Int) {
        for arc in state.arcs {
            writeStateArc(arc, outputBytes, jumpBytes)
        }

        output.writeShort(state.arcs.count)
        written += 2
    }

    private func writeStateArc(_ arc: FSTArc, _ outputBytes: Int, _ jumpBytes: Int) {
        let arcSize = 2 + jumpBytes + outputBytes // label + jump + output

        output.writeShort(Int(arc.label))
        writeIntValue(arc.destination?.targetJumpAddress ?? -1, jumpBytes)
        writeIntValue(arc.output, outputBytes)

        written += arcSize
    }

    private func writeIntValue(_ value: Int, _ bytes: Int) {
        switch bytes {
        case 0:
            break
        case 1:
            output.writeByte(UInt8(truncatingIfNeeded: value))
        case 2:
            output.writeByte(UInt8(truncatingIfNeeded: value >> 8))
            output.writeByte(UInt8(truncatingIfNeeded: value))
        case 3:
            output.writeByte(UInt8(truncatingIfNeeded: value >> 16))
            output.writeByte(UInt8(truncatingIfNeeded: value >> 8))
            output.writeByte(UInt8(truncatingIfNeeded: value))
        default:
            output.writeByte(UInt8(truncatingIfNeeded: value >> 24))
            output.writeByte(UInt8(truncatingIfNeeded: value >> 16))
            output.writeByte(UInt8(truncatingIfNeeded: value >> 8))
            output.writeByte(UInt8(truncatingIfNeeded: value))
        }
    }

    private func maxJumpAddressBytes(_ state: FSTState) -> Int {
        var maxJumpAddress = 0
        for arc in state.arcs {
            let jumpAddress = arc.destination?.targetJumpAddress ?? -1
            if maxJumpAddress < jumpAddress {
                maxJumpAddress = jumpAddress
            }
        }
        return byteCount(maxJumpAddress)
    }

    private func maxOutputBytes(_ state: FSTState) -> Int {
        var maxOutput = 0
        for arc in state.arcs where maxOutput < arc.output {
            maxOutput = arc.output
        }
        if maxOutput == 0 { return 0 }
        return byteCount(maxOutput)
    }

    private func byteCount(_ value: Int) -> Int {
        if value < 256 { return 1 }
        if value < 65536 { return 2 }
        if value < 16_777_216 { return 3 }
        return 4
    }
}

/// Builds `fst.bin` from the dictionary's surface forms.
public struct SurfaceFormFSTCompiler {

    private let surfaces: [String]

    public init(surfaces: [String]) {
        self.surfaces = surfaces
    }

    public func compile() -> [UInt8] {
        // De-duplicate, then sort by UTF-16 code unit -- the builder requires
        // presorted input and the runtime's binary search assumes this order.
        let unique = Set(surfaces).map { JString($0) }.sorted()

        let builder = FSTBuilder()
        builder.build(unique, nil)

        let output = DataOutput()
        ByteBufferIO.write(output, ByteBuffer(bytes: builder.compiler.bytes))
        return output.bytes
    }
}
