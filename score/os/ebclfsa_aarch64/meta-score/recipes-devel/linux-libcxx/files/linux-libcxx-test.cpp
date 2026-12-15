/********************************************************************************
 * Copyright (c) 2026 Contributors to the Eclipse Foundation
 *
 * See the NOTICE file(s) distributed with this work for additional
 * information regarding copyright ownership.
 *
 * This program and the accompanying materials are made available under the
 * terms of the Apache License Version 2.0 which is available at
 * https://www.apache.org/licenses/LICENSE-2.0
 *
 * SPDX-License-Identifier: Apache-2.0
 ********************************************************************************/

#include <exception>
#include <iostream>
#include <stdexcept>
#include <string>
#include <thread>
#include <typeinfo>

class Base {
public:
    virtual ~Base() = default;
};

class Derived : public Base {};

int main() {
    std::string result;
    std::thread worker([&result] {
        try {
            Derived value;
            Base& base = value;
            if (dynamic_cast<Derived*>(&base) == nullptr ||
                typeid(base) != typeid(Derived)) {
                throw std::runtime_error("RTTI failed");
            }
            throw std::runtime_error("exception handled in thread");
        } catch (const std::runtime_error& error) {
            result = error.what();
        }
    });
    worker.join();
    if (result != "exception handled in thread") {
        std::cerr << "Unexpected result: " << result << '\n';
        return 1;
    }
    std::cout << result << '\n';
}
