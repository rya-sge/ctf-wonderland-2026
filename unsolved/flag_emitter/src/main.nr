use aztec::macros::aztec;

#[aztec]
pub contract FlagEmitter {
    use aztec::{
        macros::functions::external,
        protocol::address::AztecAddress,
    };

    #[external("public")]
    fn emit_flag(solver: AztecAddress) {
        // In CTF context: recording the solver on-chain signals challenge completion.
    }
}
