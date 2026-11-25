// =============================================================================
// Class       : gpio_stimulus_seq
// Project     : Dual-Core RV32I SoC UVM Verification Environment
// Description : Fixed (16'h1234 self-test) and constrained-random GPIO input
//               stimulus sequences.
// =============================================================================
`ifndef GPIO_STIMULUS_SEQ_SV
`define GPIO_STIMULUS_SEQ_SV

class gpio_fixed_seq extends uvm_sequence #(gpio_item);
    `uvm_object_utils(gpio_fixed_seq)

    logic [15:0] fixed_val;
    int unsigned hold_cycles;

    function new(string name = "gpio_fixed_seq");
        super.new(name);
        fixed_val   = 16'h1234;
        hold_cycles = 8;
    endfunction

    virtual task body();
        gpio_item req;
        req = gpio_item::type_id::create("gpio_fixed_req");
        start_item(req);
        req.gpio_in     = fixed_val;
        req.hold_cycles = hold_cycles;
        finish_item(req);
    endtask
endclass

class gpio_random_stress_seq extends uvm_sequence #(gpio_item);
    `uvm_object_utils(gpio_random_stress_seq)

    int unsigned num_items;

    function new(string name = "gpio_random_stress_seq");
        super.new(name);
        num_items = 20;
    endfunction

    virtual task body();
        gpio_item req;
        logic [15:0] corners [0:4] = '{16'h0000, 16'hFFFF, 16'hA55A, 16'h5AA5, 16'h1234};

        // Drive corner vectors first
        for (int i = 0; i < 5; i++) begin
            req = gpio_item::type_id::create($sformatf("gpio_corner_%0d", i));
            start_item(req);
            req.gpio_in     = corners[i];
            req.hold_cycles = 8;
            finish_item(req);
        end

        // Drive constrained-random patterns
        for (int unsigned k = 0; k < num_items; k++) begin
            req = gpio_item::type_id::create($sformatf("gpio_rand_%0d", k));
            start_item(req);
            if (!req.randomize() with { hold_cycles inside {[4:24]}; }) begin
                `uvm_fatal("GPIO_SEQ", "Randomization failed for gpio_item")
            end
            finish_item(req);
        end
    endtask
endclass

`endif
