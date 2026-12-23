#include "coremark.h"
#include "lab.h"

// One 2K performance iteration for RTL comparison, not a reportable CoreMark score.
static volatile ee_s16 seeds[] = {0, 0, 0x66};
static _Alignas(list_head) ee_u8 data[2000];

int main(void) {
  core_results r = {
    .seed1 = seeds[0], .seed2 = seeds[1], .seed3 = seeds[2],
    .iterations = 1, .execs = ALL_ALGORITHMS_MASK, .datasize = sizeof data / NUM_ALGORITHMS
  };
  r.memblock[3] = data + 2 * r.datasize;
  r.list = core_list_init(r.datasize, (list_head *)data, r.seed1);
  core_init_matrix(r.datasize, data + r.datasize, r.seed1 | ((ee_s32)r.seed2 << 16), &r.mat);
  core_init_state(r.datasize, r.seed1, r.memblock[3]);

  lab_start();
  iterate(&r);
  lab_stop();

  // core_main.c: known_id 3. For one iteration crcfinal must equal crclist.
  lab_word((unsigned)r.crclist << 16 | r.crcmatrix);
  lab_word((unsigned)r.crcstate << 16 | r.crc);
  return (r.crclist != 0xe714) | ((r.crcmatrix != 0x1fd7) << 1) |
         ((r.crcstate != 0x8e3a) << 2) | ((r.crc != 0xe714) << 3);
}
