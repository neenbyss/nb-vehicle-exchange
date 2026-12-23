import { call, showError, session } from '@/stores/session';
import { createStore } from '@/stores/createStore';
import type { Contract } from '@/types/api';

interface ContractSignState {
  contract: Contract | null;
  busy: boolean;
  signed: boolean;
}

export const contractSign = createStore<ContractSignState>({
  contract: null,
  busy: false,
  signed: false,
});

export function setContract(contract: Contract | null) {
  contractSign.set({ contract, busy: false, signed: false });
}

export function openSign(contractId: number) {
  call<Contract>('getContract', { contractId })
    .then((data) => {
      contractSign.set({ contract: data, busy: false, signed: false });
    })
    .catch((err) => {
      showError(err);
      contractSign.set({ contract: null, busy: false, signed: false });
    });
}

export function generateContractItem(contractId: number) {
  call<{ contractId: number }>('contractItemGenerate', { contractId })
    .then(() => {
      session.set({ message: 'negotiation.physical_generated', messageTone: 'success' });
    })
    .catch((err) => {
      showError(err);
    });
}

export function signContract() {
  const state = contractSign.get();
  if (!state.contract || state.busy || state.signed) return;
  contractSign.set({ ...state, busy: true });

  call<{ completed: boolean; contract?: Contract }>('contractItemUse', { contractId: state.contract.id })
    .then((data) => {
      if (data.completed) {
        contractSign.set({ contract: state.contract, busy: false, signed: true });
      } else if (data.contract) {
        contractSign.set({ contract: data.contract, busy: false, signed: false });
      } else {
        contractSign.set({ ...state, busy: false });
      }
    })
    .catch((err) => {
      showError(err);
      contractSign.set({ ...state, busy: false });
    });
}